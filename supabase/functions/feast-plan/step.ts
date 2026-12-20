// One step of a feast run. Pure orchestration over injected seams: the store
// (`run.ts`), the app's compiled Dart (`domain.ts`), the household's model,
// the notifier and the clock.
//
// A step claims the run's lease, reads where it stands, and does at most one
// model call:
//
//   queued    the start: each dish's breakdown key, the cache looked up, the
//             spend carried from earlier runs, every older run replaced
//   recipes   up to three recipes leased and broken down at once (each its
//             own call, committed by itself), or, once all are done, the
//             setup and the first turn (no call)
//   planning  one collation turn, then its tools run in the same commit:
//             `check_plan`/`submit_plan` by the checker, `ask_cook` by
//             pausing at `asking`
//   asking    a cook's answer applied, or the hour's reminder said
//
// and any reply a cook sent (stop, keep planning, use it as it is, allow
// another $5, try again) before that. Every paid answer is stored with its
// spend before anything acts on it, and a step looks for its answer before it
// calls, so a retried step never pays twice for one that was stored.

import type {
  FeastAdapter,
  FeastMessage,
  FeastReply,
} from "../_shared/feast_types.ts";
import type {
  FeastRunNotice,
  FeastRunNoticeRun,
  FeastRunNotifier,
} from "../_shared/feast_run_notify.ts";
import {
  claudeKeyFailure,
  KEY_FAILURES,
  type KeyFailureCode,
} from "../_shared/failures.ts";
import { ImportError } from "../_shared/errors.ts";
import { CLAUDE_FEAST_MODEL } from "../_shared/adapters/claude_feast.ts";
import { FEAST_BREAKDOWN_SCHEMA_VERSION } from "../_shared/prompts/feast.ts";
import {
  cookAnswer,
  draftOf,
  FeastChecks,
  unpassedOption,
} from "../_shared/feast_checks.ts";
import {
  type FeastDomain,
  FeastUnreadable,
  type FeastViolation,
} from "./domain.ts";
import {
  type DishRow,
  type FeastRunStore,
  GOING,
  type MessageRow,
  type RunAnswer,
  type RunCommit,
  type RunError,
  RUNNABLE,
  type RunQuestion,
  type RunRow,
  type RunState,
  type RunStatus,
} from "./run.ts";

// --- The rules ---------------------------------------------------------------

/** The most turns the agent takes in a round; *Keep planning* buys as many
 *  again. The relay's `FEAST_TURN_CAP`, held equal by a test. */
export const FEAST_PLAN_TURN_CAP = 15;

/** The most rounds a run may have. The relay's `FEAST_MAX_ROUNDS`. */
export const FEAST_PLAN_MAX_ROUNDS = 10;

/** Recipes broken down at once, as the phone did. */
export const FEAST_PLAN_PARALLEL = 3;

/** The most dishes a run may hold. */
export const FEAST_PLAN_MAX_DISHES = 15;

/** A step's lease: longer than any worker can live (400 s), so a live step
 *  is never doubled. */
export const FEAST_PLAN_LEASE_MS = 420_000;

/** How long a step that could not reach Claude waits before the watchdog
 *  tries it again. */
export const FEAST_PLAN_RETRY_MS = 60_000;

/** A step tried this many times without moving stops the run. */
export const FEAST_PLAN_TRIES = 3;

/** What a run may cost on its own: the server's, never the app's. */
export const FEAST_PLAN_CAP_USD = 5;

/** *Allow another $5*. */
export const FEAST_PLAN_MORE_USD = 5;

/** A question waits this long before its one reminder. */
export const FEAST_PLAN_REMIND_MS = 60 * 60_000;

/** The pinned model's rates in US dollars per million tokens (the feast
 *  README's, from `evals/runner/pricing.ts`, row `claude-opus-5-5`). */
export const FEAST_RATES = {
  input: 4,
  output: 20,
  cacheRead: 0.2,
  cacheWrite: 5,
} as const;

/** One call's billed usage in dollars. A count the API left out is zero. */
export function usageUsd(usage: Record<string, unknown> | null): number {
  const n = (k: string) => {
    const v = usage?.[k];
    return typeof v === "number" && v > 0 ? v : 0;
  };
  return (n("input_tokens") * FEAST_RATES.input +
    n("output_tokens") * FEAST_RATES.output +
    n("cache_read_tokens") * FEAST_RATES.cacheRead +
    n("cache_write_tokens") * FEAST_RATES.cacheWrite) / 1e6;
}

/** The words a run stops with. The key's are every Claude door's. */
export const RUN_ERRORS = {
  unreachable: "Couldn’t reach Claude.",
  refused: "Claude wouldn’t plan this one.",
  no_plan: "Claude stopped before the plan was done.",
  unreadable: "Something this feast was planned from couldn’t be read. " +
    "Plan it again.",
} as const;

function runError(code: keyof typeof RUN_ERRORS): RunError {
  return { message: RUN_ERRORS[code], code };
}

function keyError(code: KeyFailureCode): RunError {
  return { message: KEY_FAILURES[code].error, code };
}

/** A feast's day has passed everywhere on Earth: two days after its date,
 *  at midnight UTC. The watchdog's rule too (migration 0069). */
export function feastDayPassed(day: string, now: Date): boolean {
  const at = Date.parse(`${day}T00:00:00Z`);
  return Number.isFinite(at) && now.getTime() >= at + 2 * 86_400_000;
}

// --- The seams ---------------------------------------------------------------

/** The household's model, or the key failure that keeps it closed. */
export type OpenModel = (
  familyId: string,
) => Promise<FeastAdapter | { code: KeyFailureCode }>;

export interface FeastPlanDeps {
  store: FeastRunStore;
  domain: FeastDomain;
  openModel: OpenModel;
  notifier: FeastRunNotifier;
  now(): Date;
  newId(): string;
  /** The leases this worker holds, ended early when it shuts down. */
  leases?: Set<string>;
}

// --- What a step decides -----------------------------------------------------

type Decision =
  | { do: "commit"; commit: RunCommit; notices?: FeastRunNotice[] }
  | { do: "turn" }
  | { do: "dispatch" }
  | { do: "idle" };

function iso(now: Date): string {
  return now.toISOString();
}

function noticeRun(state: RunState): FeastRunNoticeRun {
  return {
    runId: state.run.id,
    homeId: state.run.household_id,
    feastId: state.run.feast_id,
    title: state.feast?.name ?? "Your feast",
    day: state.feast?.day ?? "",
  };
}

/** The run stopped, the marker cleared, and every device told. */
function stopped(
  state: RunState,
  now: Date,
  error: RunError | null,
  extra: Partial<RunCommit> = {},
): Decision {
  return {
    do: "commit",
    commit: {
      ...extra,
      set: {
        status: "stopped",
        question: null,
        error,
        finished_at: iso(now),
        ...extra.set,
      },
      progress: true,
      marker: "clear",
    },
    notices: [{
      kind: "stopped",
      run: noticeRun(state),
      message: error?.message ?? null,
    }],
  };
}

/** Where a run carries on from after a cap is raised or a failure is tried
 *  again: its recipes until the conversation has begun. */
function resumed(state: RunState): RunStatus {
  return state.run.setup == null ? "recipes" : "planning";
}

/** The first reply that applies, with those before it that do not. */
function replyDecision(
  state: RunState,
  now: Date,
  domain: FeastDomain,
): Decision | null {
  const { run } = state;
  const skipped: string[] = [];
  for (const reply of state.replies) {
    const applied = [...skipped, reply.id];
    const commit = (c: Omit<RunCommit, "repliesApplied">): Decision => ({
      do: "commit",
      commit: { ...c, repliesApplied: applied },
    });
    switch (reply.kind) {
      case "stop":
        if (GOING.includes(run.status)) {
          const d = stopped(state, now, null);
          if (d.do === "commit") d.commit.repliesApplied = applied;
          return d;
        }
        break;
      case "answer":
        if (
          run.status === "asking" && run.question &&
          reply.tool_use_id === run.question.tool_use_id &&
          reply.answer != null
        ) {
          return answered(
            state,
            now,
            {
              tool_use_id: reply.tool_use_id,
              topic: run.question.topic,
              ...(run.question.when ? { when: run.question.when } : {}),
              answer: reply.answer,
              member_id: reply.member_id,
            },
            applied,
            domain,
          );
        }
        break;
      case "keep_planning":
        if (
          run.status === "not_quite" && reply.round === run.round &&
          run.round < FEAST_PLAN_MAX_ROUNDS
        ) {
          return commit({
            set: {
              status: "planning",
              round: run.round + 1,
              finished_at: null,
            },
            progress: true,
            marker: "set",
          });
        }
        break;
      case "use_as_is":
        if (
          (run.status === "not_quite" || run.status === "capped") &&
          run.best_plan && run.setup
        ) {
          return {
            do: "commit",
            commit: {
              set: { status: "kept", finished_at: iso(now) },
              progress: true,
              repliesApplied: applied,
              plan: {
                plan: run.best_plan,
                setup: run.setup,
                fingerprint: run.fingerprint,
                clashes: run.best_violations ?? [],
                spentUsd: run.carried_usd + run.spent_usd,
                plannedBy: run.requested_by,
              },
              marker: "clear",
            },
          };
        }
        break;
      case "allow_more":
        if (run.status === "capped") {
          return commit({
            set: {
              status: resumed(state),
              cap_usd: run.cap_usd + FEAST_PLAN_MORE_USD,
              finished_at: null,
            },
            progress: true,
            marker: "set",
          });
        }
        break;
      case "try_again":
        if (run.status === "stopped" && run.error != null) {
          const status = resumed(state);
          return commit({
            set: { status, error: null, finished_at: null },
            progress: true,
            marker: "set",
            dishes: status === "recipes"
              ? state.dishes
                .filter((d) => d.status === "failed" || d.status === "going")
                .map((d) => ({
                  id: d.id,
                  set: { status: "waiting", attempts: 0, error: null },
                }))
              : undefined,
          });
        }
        break;
    }
    skipped.push(reply.id);
  }
  if (skipped.length === 0) return null;
  // Nothing applies: they are put by, and the claim was nobody's work.
  return {
    do: "commit",
    commit: { set: {}, progress: false, repliesApplied: skipped },
  };
}

/** The cook's [answer] applied to the question waiting, and the turn's tools
 *  run on from it, in one commit. */
function answered(
  state: RunState,
  now: Date,
  answer: RunAnswer,
  applied: string[],
  domain: FeastDomain,
): Decision {
  const answers = [...state.run.answers, answer];
  const tools = runTools(
    { ...state, run: { ...state.run, answers } },
    now,
    domain,
  );
  return {
    do: "commit",
    commit: {
      ...tools.commit,
      set: { answers, ...tools.commit.set },
      repliesApplied: applied,
    },
    notices: tools.notices,
  };
}

/** Each `tool_use` block of an assistant message. */
function toolUses(content: unknown): Record<string, unknown>[] {
  if (!Array.isArray(content)) return [];
  return content.filter((b) =>
    b && typeof b === "object" && (b as Record<string, unknown>).type ===
      "tool_use"
  ) as Record<string, unknown>[];
}

/** An `ask_cook` input read, or why it cannot be asked: the phone's old
 *  reading, word for word. */
export function readQuestion(
  input: unknown,
): { question: Omit<RunQuestion, "tool_use_id"> } | { error: string } {
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    return { error: "input: expected an object" };
  }
  const i = input as Record<string, unknown>;
  if (typeof i.question !== "string" || i.question.trim() === "") {
    return { error: "input.question: required" };
  }
  const options = i.options;
  if (!Array.isArray(options) || options.length < 2 || options.length > 4) {
    return { error: "input.options: give 2 to 4" };
  }
  const read: RunQuestion["options"] = [];
  for (const [n, o] of options.entries()) {
    const option = o && typeof o === "object"
      ? o as Record<string, unknown>
      : {};
    const { label, description, lines } = option;
    if (typeof label !== "string" || label.trim() === "") {
      return { error: `input.options[${n}].label: required` };
    }
    read.push({
      label: label.trim(),
      description: typeof description === "string" ? description.trim() : "",
      lines: Array.isArray(lines)
        ? lines.flatMap((l) =>
          typeof l === "string" && l.trim() !== "" ? [l.trim()] : []
        )
        : [],
    });
  }
  return {
    question: {
      topic: typeof i.topic === "string" ? i.topic : "other",
      when: typeof i.when === "string" ? i.when.trim() : "",
      question: i.question.trim(),
      options: read,
    },
  };
}

/** The first task's start, `HH:MM`, of a plan. */
function firstStart(plan: Record<string, unknown>): string | null {
  const tasks = Array.isArray(plan.tasks) ? plan.tasks : [];
  const starts = tasks
    .map((t) => (t as Record<string, unknown>)?.start)
    .filter((s): s is string => typeof s === "string")
    .sort();
  return starts[0] ?? null;
}

/**
 * The last assistant turn's tools, run: each `check_plan` and `submit_plan`
 * by the checker, each `ask_cook` answered from the run's answers or, the
 * first time, asked. Returns what the commit sets: the question that pauses
 * the run, the plan a passing `submit_plan` keeps, or the user turn of tool
 * results that the next turn sends.
 *
 * The checks so far are rebuilt from the conversation before this turn (the
 * first turn's draft, `c1`, then each `check_plan` input;
 * `_shared/feast_checks.ts`), so a patch, a submit by id and an option's
 * check name the plans they named when they were sent. A question is
 * refused while an option's plan has not passed, as a failing submit is.
 */
export function runTools(
  state: RunState,
  now: Date,
  domain: FeastDomain,
): { commit: RunCommit; notices: FeastRunNotice[] } {
  const { run } = state;
  const last = state.messages[state.messages.length - 1];
  const results: Record<string, unknown>[] = [];
  let best:
    | { plan: Record<string, unknown>; violations: FeastViolation[] }
    | null = null;
  const bestSet = (): Partial<RunRow> =>
    best ? { best_plan: best.plan, best_violations: best.violations } : {};
  const result = (id: string, text: string) =>
    results.push({ type: "tool_result", tool_use_id: id, content: text });
  const checks = FeastChecks.fromConversation(state.messages.slice(0, -1));
  const passes = new Map<string, boolean>();
  const passed = (check: string) => {
    if (!passes.has(check)) {
      passes.set(check, domain.check(run.setup, checks.plan(check)).value.ok);
    }
    return passes.get(check)!;
  };

  for (const call of toolUses(last.content)) {
    const id = String(call.id);
    const input = call.input as Record<string, unknown> | undefined;
    switch (call.name) {
      case "ask_cook": {
        const read = readQuestion(input);
        if ("error" in read) {
          result(id, JSON.stringify({ error: read.error }));
          break;
        }
        const named = checks.optionChecks(input);
        const refused = "error" in named
          ? named.error
          : unpassedOption(input, named.checks, passed);
        if (refused) {
          result(id, JSON.stringify({ error: refused }));
          break;
        }
        const given = run.answers.find((a) => a.tool_use_id === id);
        if (given) {
          result(id, JSON.stringify(cookAnswer(given.answer, input)));
          break;
        }
        const question: RunQuestion = { tool_use_id: id, ...read.question };
        return {
          commit: {
            set: {
              status: "asking",
              question,
              asked_at: iso(now),
              reminded_at: null,
              ...bestSet(),
            },
            progress: true,
          },
          notices: [{
            kind: "question",
            run: noticeRun(state),
            topic: question.topic,
            question: question.question,
          }],
        };
      }
      case "check_plan":
      case "submit_plan": {
        const read = call.name === "check_plan"
          ? checks.add(input)
          : checks.submitted(input);
        if ("error" in read) {
          result(id, JSON.stringify({ ok: false, error: read.error }));
          break;
        }
        const plan = read.plan;
        const checked = domain.check(run.setup, plan);
        result(
          id,
          read.check
            ? JSON.stringify({ check: read.check, ...checked.value })
            : checked.text,
        );
        if ("violations" in checked.value) {
          best = { plan, violations: checked.value.violations };
        }
        if (call.name === "submit_plan" && checked.value.ok && best) {
          const kept = best as {
            plan: Record<string, unknown>;
            violations: FeastViolation[];
          };
          return {
            commit: {
              set: {
                status: "ready",
                question: null,
                finished_at: iso(now),
                ...bestSet(),
              },
              progress: true,
              plan: {
                plan: kept.plan,
                setup: run.setup!,
                fingerprint: run.fingerprint,
                clashes: null,
                spentUsd: run.carried_usd + run.spent_usd,
                plannedBy: run.requested_by,
              },
              marker: "clear",
            },
            notices: [{
              kind: "planned",
              run: noticeRun(state),
              startAt: firstStart(kept.plan),
              eatAt: String(
                (run.setup as Record<string, unknown>)?.serve_at ?? "",
              ),
            }],
          };
        }
        break;
      }
      default:
        result(id, JSON.stringify({ error: `There is no tool ${call.name}.` }));
    }
  }
  return {
    commit: {
      set: { status: "planning", question: null, ...bestSet() },
      progress: true,
      messages: [{
        seq: last.seq + 1,
        role: "user",
        content: results,
        usage: null,
      }],
    },
    notices: [],
  };
}

/** The start: each dish keyed, those the household has broken down before
 *  done at once, and the spend and the cap carried from earlier runs. */
async function start(
  state: RunState,
  now: Date,
  deps: FeastPlanDeps,
): Promise<Decision> {
  const { run } = state;
  const wanted = Number(run.inputs?.dishes);
  if (!Number.isInteger(wanted) || wanted < 1) {
    return stopped(state, now, runError("unreadable"));
  }
  if (state.dishes.length < wanted) return { do: "idle" };
  if (state.dishes.length > FEAST_PLAN_MAX_DISHES) {
    return stopped(state, now, runError("unreadable"));
  }
  const keys = new Map<string, string>();
  try {
    for (const d of state.dishes) keys.set(d.id, deps.domain.key(d.payload));
  } catch (e) {
    if (e instanceof FeastUnreadable) {
      return stopped(state, now, runError("unreadable"));
    }
    throw e;
  }
  const cached = await deps.store.cached(state.familyId, [...keys.values()]);
  const dishes = state.dishes.map((d) => {
    const key = keys.get(d.id)!;
    const stored = cached.get(key);
    const usable = stored != null &&
      deps.domain.problems(stored, d.payload).length === 0;
    return {
      id: d.id,
      set: {
        breakdown_key: key,
        status: usable ? "done_before" as const : "waiting" as const,
      },
    };
  });
  return {
    do: "commit",
    commit: {
      set: {
        status: "recipes",
        started_at: iso(now),
        carried_usd: state.priorSpent,
        cap_usd: Math.max(FEAST_PLAN_CAP_USD, state.priorCap ?? 0),
      },
      progress: true,
      dishes,
      marker: "set",
      replaceOthers: true,
    },
  };
}

/** Every recipe gone through: the setup and the first turn, no call. */
async function begin(
  state: RunState,
  now: Date,
  deps: FeastPlanDeps,
): Promise<Decision> {
  const dishes = [...state.dishes].sort((a, b) => a.idx - b.idx);
  const cached = await deps.store.cached(
    state.familyId,
    dishes.map((d) => d.breakdown_key ?? ""),
  );
  const lost = dishes.filter((d) => !cached.has(d.breakdown_key ?? ""));
  if (lost.length > 0) {
    // A breakdown gone from the cache since: it is gone through again.
    return {
      do: "commit",
      commit: {
        set: {},
        progress: true,
        dishes: lost.map((d) => ({ id: d.id, set: { status: "waiting" } })),
      },
    };
  }
  let begun;
  try {
    begun = deps.domain.begin(
      state.run.inputs,
      dishes.map((d) => d.payload),
      dishes.map((d) => cached.get(d.breakdown_key!)),
    );
  } catch (e) {
    if (e instanceof FeastUnreadable) {
      return stopped(state, now, runError("unreadable"));
    }
    throw e;
  }
  // Code's draft is the run's best plan until the model checks a better one.
  const draft = readDraft(begun.first_turn);
  return {
    do: "commit",
    commit: {
      set: {
        status: "planning",
        setup: begun.setup,
        planning_started_at: iso(now),
        ...(draft
          ? { best_plan: draft.plan, best_violations: draft.violations }
          : {}),
      },
      progress: true,
      messages: [{
        seq: 0,
        role: "user",
        content: begun.first_turn,
        usage: null,
      }],
    },
  };
}

/** The first turn's draft plan and what the checker said of it, or null. */
function readDraft(
  firstTurn: string,
): { plan: Record<string, unknown>; violations: FeastViolation[] } | null {
  const plan = draftOf([{ role: "user", content: firstTurn }]);
  if (!plan || typeof plan !== "object") return null;
  const draft = JSON.parse(firstTurn).draft as { violations?: unknown };
  return {
    plan: plan as Record<string, unknown>,
    violations: Array.isArray(draft.violations)
      ? draft.violations as FeastViolation[]
      : [],
  };
}

/** What the step does, read from where the run stands. */
async function decide(
  state: RunState,
  now: Date,
  deps: FeastPlanDeps,
): Promise<Decision> {
  const { run } = state;
  if (["ready", "kept", "replaced"].includes(run.status)) return { do: "idle" };

  // A feast taken off the Week, or past, has no planning.
  if (
    GOING.includes(run.status) &&
    (!state.feast || state.feast.deleted ||
      feastDayPassed(state.feast.day, now))
  ) {
    return stopped(state, now, null);
  }

  const reply = replyDecision(state, now, deps.domain);
  if (reply) return reply;

  if (RUNNABLE.includes(run.status) && run.attempts > FEAST_PLAN_TRIES) {
    return stopped(state, now, run.error ?? runError("unreachable"));
  }

  switch (run.status) {
    case "queued":
      return await start(state, now, deps);
    case "recipes": {
      const done = state.dishes.every((d) =>
        d.status === "done" || d.status === "done_before"
      );
      return done ? await begin(state, now, deps) : { do: "dispatch" };
    }
    case "planning": {
      const last = state.messages[state.messages.length - 1];
      if (!last) return stopped(state, now, runError("unreadable"));
      if (last.role === "assistant") {
        const tools = runTools(state, now, deps.domain);
        return { do: "commit", ...tools };
      }
      if (run.turns >= run.round * FEAST_PLAN_TURN_CAP) {
        return {
          do: "commit",
          commit: {
            set: { status: "not_quite", finished_at: iso(now) },
            progress: true,
            marker: "clear",
          },
          notices: [{
            kind: "not_quite",
            run: noticeRun(state),
            capped: false,
          }],
        };
      }
      if (run.carried_usd + run.spent_usd >= run.cap_usd) {
        return capped(state, now);
      }
      return { do: "turn" };
    }
    case "asking": {
      const asked = run.asked_at ? Date.parse(run.asked_at) : NaN;
      if (
        run.question && run.reminded_at == null &&
        now.getTime() - asked >= FEAST_PLAN_REMIND_MS
      ) {
        return {
          do: "commit",
          commit: { set: { reminded_at: iso(now) }, progress: false },
          notices: [{
            kind: "reminder",
            run: noticeRun(state),
            topic: run.question.topic,
            question: run.question.question,
          }],
        };
      }
      return { do: "idle" };
    }
    default:
      return { do: "idle" };
  }
}

function capped(state: RunState, now: Date): Decision {
  return {
    do: "commit",
    commit: {
      set: { status: "capped", finished_at: iso(now) },
      progress: true,
      marker: "clear",
    },
    notices: [{ kind: "not_quite", run: noticeRun(state), capped: true }],
  };
}

// --- Doing it ----------------------------------------------------------------

async function tell(deps: FeastPlanDeps, notices: FeastRunNotice[] = []) {
  for (const n of notices) {
    try {
      await deps.notifier.notify(n);
    } catch (e) {
      console.error(
        `feast-plan: run ${n.run.runId}: the ${n.kind} notice failed (${
          e instanceof Error ? e.name : "unknown"
        })`,
      );
    }
  }
}

/** A thrown failure, read: a household-key failure, a model answer that
 *  could not be read, or anything else (tried again). */
function failureOf(e: unknown): { key: KeyFailureCode } | { other: true } {
  const code = claudeKeyFailure(e);
  return code ? { key: code } : { other: true };
}

/**
 * Runs one step of [runId]. Never throws: whatever fails gives the lease
 * back for the watchdog to try again.
 */
export async function feastPlanStep(
  runId: string,
  deps: FeastPlanDeps,
): Promise<void> {
  const lease = deps.newId();
  deps.leases?.add(lease);
  try {
    const state = await deps.store.claim(runId, lease);
    if (!state) return;
    try {
      await stepWith(state, lease, deps);
    } catch (e) {
      console.error(
        `feast-plan: run ${runId}: the step failed: ${
          e instanceof Error ? `${e.name}: ${e.message}` : "unknown"
        }`,
      );
      await deps.store.release(runId, lease, {
        counted: true,
        retryInMs: FEAST_PLAN_RETRY_MS,
      });
    }
  } catch (e) {
    console.error(
      `feast-plan: run ${runId}: the store failed: ${
        e instanceof Error ? e.name : "unknown"
      }`,
    );
  } finally {
    deps.leases?.delete(lease);
  }
}

async function stepWith(
  state: RunState,
  lease: string,
  deps: FeastPlanDeps,
): Promise<void> {
  const now = deps.now();
  const decision = await decide(state, now, deps);
  switch (decision.do) {
    case "idle":
      await deps.store.release(state.run.id, lease, { counted: false });
      return;
    case "commit":
      if (await deps.store.commit(state, lease, decision.commit)) {
        await tell(deps, decision.notices);
      }
      return;
    case "dispatch":
      await deps.store.release(state.run.id, lease, { counted: false });
      await dispatch(state, deps);
      return;
    case "turn":
      await turn(state, lease, deps);
      return;
  }
}

/** One collation call, stored with its spend, and its tools run. */
async function turn(
  state: RunState,
  lease: string,
  deps: FeastPlanDeps,
): Promise<void> {
  const { run } = state;
  const opened = await deps.openModel(state.familyId);
  if ("code" in opened) {
    const d = stopped(state, deps.now(), keyError(opened.code));
    if (d.do === "commit" && await deps.store.commit(state, lease, d.commit)) {
      await tell(deps, d.notices);
    }
    return;
  }
  let reply: FeastReply;
  try {
    reply = await opened.collate(
      state.messages.map((m) => ({
        role: m.role,
        content: m.content as FeastMessage["content"],
      })),
    );
  } catch (e) {
    await failed(state, lease, deps, e);
    return;
  }
  const now = deps.now();
  const usage = reply.usage as unknown as Record<string, unknown>;
  const spend = usageUsd(usage);
  if (reply.stop_reason === "refusal") {
    const d = stopped(state, now, runError("refused"), {
      set: {},
      spend,
    });
    if (d.do === "commit" && await deps.store.commit(state, lease, d.commit)) {
      await tell(deps, d.notices);
    }
    return;
  }
  if (toolUses(reply.content).length === 0) {
    // Not kept: the conversation must end on the app's side, so trying
    // again asks for this turn afresh.
    const d = stopped(state, now, runError("no_plan"), { set: {}, spend });
    if (d.do === "commit" && await deps.store.commit(state, lease, d.commit)) {
      await tell(deps, d.notices);
    }
    return;
  }
  const last = state.messages[state.messages.length - 1];
  const assistant: MessageRow = {
    seq: last.seq + 1,
    role: "assistant",
    content: reply.content,
    usage,
  };
  const next: RunState = {
    ...state,
    run: {
      ...run,
      spent_usd: run.spent_usd + spend,
      turns: run.turns + 1,
    },
    messages: [...state.messages, assistant],
  };
  const tools = runTools(next, now, deps.domain);
  const commit: RunCommit = {
    ...tools.commit,
    spend,
    turns: 1,
    messages: [assistant, ...(tools.commit.messages ?? [])],
  };
  if (await deps.store.commit(state, lease, commit)) {
    await tell(deps, tools.notices);
  }
}

/** A call that threw: a key failure stops the run; anything else is tried
 *  again in a minute, the busy key's words kept for if its tries run out. */
async function failed(
  state: RunState,
  lease: string,
  deps: FeastPlanDeps,
  e: unknown,
): Promise<void> {
  const failure = failureOf(e);
  if ("key" in failure && failure.key !== "busy") {
    const d = stopped(state, deps.now(), keyError(failure.key));
    if (d.do === "commit" && await deps.store.commit(state, lease, d.commit)) {
      await tell(deps, d.notices);
    }
    return;
  }
  console.error(
    `feast-plan: run ${state.run.id}: the call failed, tried again in a ` +
      `minute: ${e instanceof Error ? e.name : "unknown"}`,
  );
  await deps.store.release(state.run.id, lease, {
    counted: true,
    retryInMs: FEAST_PLAN_RETRY_MS,
    error: "key" in failure ? keyError("busy") : runError("unreachable"),
  });
}

// --- The recipes -------------------------------------------------------------

/** Leases the next recipes and breaks each down, all at once. */
async function dispatch(state: RunState, deps: FeastPlanDeps): Promise<void> {
  const lease = deps.newId();
  deps.leases?.add(lease);
  try {
    const dishes = await deps.store.claimDishes(
      state.run.id,
      lease,
      FEAST_PLAN_PARALLEL,
    );
    if (dishes.length === 0) return;
    const opened = await deps.openModel(state.familyId);
    await Promise.all(
      dishes.map((d) => breakDown(state, d, lease, opened, deps)),
    );
  } finally {
    deps.leases?.delete(lease);
  }
}

/** One recipe: the cache looked up again, else one breakdown call, checked,
 *  kept for the household and its spend added, all in one commit. */
async function breakDown(
  state: RunState,
  dish: DishRow,
  lease: string,
  opened: FeastAdapter | { code: KeyFailureCode },
  deps: FeastPlanDeps,
): Promise<void> {
  const runId = state.run.id;
  const startedAt = deps.now().getTime();
  const stop = async (error: RunError, spend = 0) => {
    if (
      await deps.store.commitDish(runId, dish.id, lease, {
        set: { status: "failed", error },
        spend,
        run: { status: "stopped", error, finished_at: iso(deps.now()) },
      })
    ) {
      await tell(deps, [{
        kind: "stopped",
        run: noticeRun(state),
        message: error.message,
      }]);
    }
  };
  try {
    const money = await deps.store.money(runId);
    if (!money || money.status !== "recipes") {
      await deps.store.releaseDish(dish.id, lease, {});
      return;
    }
    if (dish.attempts > FEAST_PLAN_TRIES) {
      await stop(runError("unreachable"));
      return;
    }
    const key = dish.breakdown_key ?? deps.domain.key(dish.payload);
    const stored = (await deps.store.cached(state.familyId, [key])).get(key);
    if (stored && deps.domain.problems(stored, dish.payload).length === 0) {
      // Another run broke it down meanwhile.
      await deps.store.commitDish(runId, dish.id, lease, {
        set: {
          status: "done",
          took_ms: deps.now().getTime() - startedAt,
        },
      });
      return;
    }
    if (money.carried_usd + money.spent_usd >= money.cap_usd) {
      if (
        await deps.store.commitDish(runId, dish.id, lease, {
          set: { status: "waiting" },
          run: { status: "capped", finished_at: iso(deps.now()) },
        })
      ) {
        await tell(deps, [{
          kind: "not_quite",
          run: noticeRun(state),
          capped: true,
        }]);
      }
      return;
    }
    if ("code" in opened) {
      await stop(keyError(opened.code));
      return;
    }
    const recipe = (dish.payload.recipe ?? {}) as Record<string, unknown>;
    const { required_sources: sources, ...rest } = recipe;
    const title = typeof recipe.title === "string" ? recipe.title : dish.title;
    let reply;
    try {
      reply = await opened.breakdown(
        rest,
        Array.isArray(sources) ? sources.map(String) : [],
      );
    } catch (e) {
      if (e instanceof ImportError) {
        await stop({
          message: `The breakdown of ${title} could not be read. Try again.`,
          code: "breakdown",
        });
        return;
      }
      const failure = failureOf(e);
      if ("key" in failure && failure.key !== "busy") {
        await stop(keyError(failure.key));
        return;
      }
      console.error(
        `feast-plan: run ${runId}: a breakdown failed, tried again in a ` +
          `minute: ${e instanceof Error ? e.name : "unknown"}`,
      );
      await deps.store.releaseDish(dish.id, lease, {
        retryInMs: FEAST_PLAN_RETRY_MS,
      });
      return;
    }
    const spend = usageUsd(reply.usage as unknown as Record<string, unknown>);
    if (!reply.breakdown) {
      await stop({
        message: `Claude declined to break down ${title}.`,
        code: "breakdown",
      }, spend);
      return;
    }
    const problems = deps.domain.problems(reply.breakdown, dish.payload);
    if (problems.length > 0) {
      await stop({
        message: `The breakdown of ${title} missed the recipe. ${problems[0]}`,
        code: "breakdown",
      }, spend);
      return;
    }
    await deps.store.commitDish(runId, dish.id, lease, {
      set: {
        status: "done",
        took_ms: deps.now().getTime() - startedAt,
        breakdown_key: key,
      },
      spend,
      breakdown: {
        key,
        recipeId: dish.recipe_id,
        servings: Number(dish.payload.servings) || 1,
        schemaVersion: FEAST_BREAKDOWN_SCHEMA_VERSION,
        model: CLAUDE_FEAST_MODEL,
        breakdown: reply.breakdown as unknown as Record<string, unknown>,
      },
    });
  } catch (e) {
    console.error(
      `feast-plan: run ${runId}: a recipe's step failed: ${
        e instanceof Error ? `${e.name}: ${e.message}` : "unknown"
      }`,
    );
    await deps.store.releaseDish(dish.id, lease, {
      retryInMs: FEAST_PLAN_RETRY_MS,
    }).catch(() => {});
  }
}
