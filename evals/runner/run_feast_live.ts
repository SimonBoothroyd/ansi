// The feast's paid check (the Feast exec plan, *The eval*). PAID: it needs
// ANTHROPIC_API_KEY and spends real money — about $1–2.50 a Christmas run at
// Opus 5.5 high, by the plan's estimate. It never runs in `run.sh`.
//
//   cd evals
//   deno run --allow-read --allow-write --allow-env=ANTHROPIC_API_KEY \
//     --allow-net=api.anthropic.com --allow-run=dart,git \
//     runner/run_feast_live.ts --case christmas [--case …] \
//     [--model claude-opus-5-5] [--effort high] [--runs 1] [--max-usd 5] \
//     [--turn-cap 15] [--keep-planning 0]
//
// One run is the app's whole feast through the real adapter and prompts:
//
//   pass 1  a breakdown per recipe (no cache: every run starts from scratch)
//   pass 2  the collation loop: the setup whole in the first turn,
//           `ask_cook` answered from the case's cook script, `check_plan` and
//           `submit_plan` by the app's Dart checker, exactly as the
//           subscription helper answers them (`feast_run.ts`'s `callTool`),
//           until a plan is submitted, the round's turn cap is reached with
//           no *Keep planning* left, or the spend guard trips
//
// Every collation turn is the request the app would send, `{mode: "collate",
// messages, round}`, held to the door's own parse (its round bound and its
// message and size caps) before the call. At a round's cap the app shows *Not
// quite there*; `--keep-planning N` taps *Keep planning* up to N times, each
// carrying on the same conversation in the next round.
//
// Each call's billed usage (input, output, cache read, cache write) is
// recorded and priced through `pricing.ts`; the run is saved beside the
// subscription runs as `runs/feast/<case>/<model>-<effort>-live-<n>/` (local
// and gitignored) and scored by `score_feast.ts`. The cost per pass is
// printed beside the subscription runs' priced counts and the plan's
// estimate.
//
// The spend guard: once the priced spend of the whole invocation passes
// `--max-usd`, no further call is made. A call is priced when it returns, so
// the last one can carry the total past the cap by up to one call's cost; a
// call that fails after the model started is billed and not counted.

import {
  CLAUDE_FEAST_EFFORT,
  CLAUDE_FEAST_MODEL,
  ClaudeFeastAdapter,
  FEAST_EFFORTS,
  type FeastEffort,
} from "../../supabase/functions/_shared/adapters/claude_feast.ts";
import {
  assistantTurns,
  FEAST_MAX_ROUNDS,
  FEAST_TURN_CAP,
  parseRequestBody,
  turnCapFor,
} from "../../supabase/functions/feast/index.ts";
import type {
  FeastAdapter,
  FeastBlock,
  FeastMessage,
  FeastReply,
} from "../../supabase/functions/_shared/feast_types.ts";
import type {
  ProviderCall,
  ProviderCallSink,
  TokenUsage,
} from "../../supabase/functions/_shared/types.ts";
import { emptyUsage } from "../../supabase/functions/_shared/adapters/usage.ts";
import {
  callTool,
  mealTurn,
  recipeTurns,
  type RunInfo,
  scoreRun,
  startRun,
  type ToolOutcome,
} from "./feast_run.ts";
import {
  addCost,
  addUsage,
  type Cost,
  costOf,
  priceRow,
  usd,
  zeroCost,
} from "./pricing.ts";

const RUNS = new URL("../runs/feast/", import.meta.url);

/** The default spend cap for one invocation, in dollars. */
export const DEFAULT_MAX_USD = 5;

/**
 * The plan's estimate for Christmas at Opus 5.5 high (its Decision log), from
 * run 8's measured sizes: what the paid check is read against.
 */
export const PLAN_ESTIMATE = {
  case: "christmas",
  model: "claude-opus-5-5",
  effort: "high",
  from_scratch: [1.10, 2.40] as const,
  cached_breakdowns: [0.75, 1.60] as const,
};

// --- Arguments ---------------------------------------------------------------

export interface LiveArgs {
  cases: string[];
  model: string;
  effort: FeastEffort;
  runs: number;
  maxUsd: number;
  /** Turns a round: the door's own cap, or fewer. */
  turnCap: number;
  /** How many times the cook taps *Keep planning* at a round's cap. */
  keepPlanning: number;
}

/** The command line, or why it cannot run. Every case named, in order. */
export function parseLiveArgs(args: string[]): LiveArgs | { error: string } {
  const out: LiveArgs = {
    cases: [],
    model: CLAUDE_FEAST_MODEL,
    effort: CLAUDE_FEAST_EFFORT,
    runs: 1,
    maxUsd: DEFAULT_MAX_USD,
    turnCap: FEAST_TURN_CAP,
    keepPlanning: 0,
  };
  for (let i = 0; i < args.length; i++) {
    const name = args[i];
    const value = args[i + 1];
    if (!name.startsWith("--") || value === undefined) {
      return { error: `unexpected ${name}` };
    }
    i++;
    switch (name) {
      case "--case":
        out.cases.push(...value.split(",").filter((c) => c !== ""));
        break;
      case "--model":
        out.model = value;
        break;
      case "--effort":
        if (!(FEAST_EFFORTS as readonly string[]).includes(value)) {
          return { error: `--effort is one of ${FEAST_EFFORTS.join(", ")}` };
        }
        out.effort = value as FeastEffort;
        break;
      case "--runs":
      case "--turn-cap": {
        const n = Number(value);
        if (!Number.isInteger(n) || n < 1) {
          return { error: `${name} is a whole number from 1` };
        }
        if (name === "--runs") out.runs = n;
        else if (n > FEAST_TURN_CAP) {
          return {
            error: `the door holds ${FEAST_TURN_CAP} turns a round: use ` +
              "--keep-planning for more",
          };
        } else out.turnCap = n;
        break;
      }
      case "--keep-planning": {
        const n = Number(value);
        if (!Number.isInteger(n) || n < 0 || n >= FEAST_MAX_ROUNDS) {
          return {
            error: `--keep-planning is a whole number from 0 to ${
              FEAST_MAX_ROUNDS - 1
            }`,
          };
        }
        out.keepPlanning = n;
        break;
      }
      case "--max-usd": {
        const n = Number(value);
        if (!Number.isFinite(n) || n <= 0) {
          return { error: "--max-usd is a positive amount in dollars" };
        }
        out.maxUsd = n;
        break;
      }
      default:
        return { error: `unknown ${name}` };
    }
  }
  if (out.cases.length === 0) return { error: "name a case with --case" };
  if (!out.cases.every((c) => /^[a-z0-9-]+$/.test(c))) {
    return { error: "--case is a case id, like christmas" };
  }
  if (!priceRow(out.model)) {
    return {
      error: `${out.model} has no row in pricing.ts, so the spend guard ` +
        "cannot price it",
    };
  }
  return out;
}

// --- Spend -------------------------------------------------------------------

/** The invocation's priced spend against its cap. */
export class SpendGuard {
  spent = 0;
  constructor(readonly maxUsd: number) {}
  add(dollars: number): void {
    this.spent += dollars;
  }
  /** True once the spend has passed the cap: no further call is made. */
  get over(): boolean {
    return this.spent > this.maxUsd;
  }
}

/** One billed call, as the run records it. */
export interface CallRecord {
  pass: "breakdown" | "collate";
  /** The dish broken down, or the collation's turn. */
  label: string;
  usage: TokenUsage | null;
  latency_ms: number;
  stop_reason: string | null;
  cost: Cost | null;
}

/** A call as the adapter reported it → the run's record, priced. */
export function recordCall(
  call: ProviderCall,
  pass: CallRecord["pass"],
  label: string,
): CallRecord {
  const stop = (call.raw as { stop_reason?: unknown } | null)?.stop_reason;
  return {
    pass,
    label,
    usage: call.usage,
    latency_ms: call.latency_ms,
    stop_reason: typeof stop === "string" ? stop : null,
    cost: costOf(call.model, call.usage),
  };
}

export interface PassTotal {
  calls: number;
  usage: TokenUsage;
  cost: Cost;
  /** The longest output one call produced: what `max_tokens` must hold. */
  max_output: number;
}

/** The calls summed per pass and in all. */
export function passTotals(
  calls: CallRecord[],
): Record<CallRecord["pass"] | "total", PassTotal> {
  const empty = (): PassTotal => ({
    calls: 0,
    usage: emptyUsage(),
    cost: zeroCost(),
    max_output: 0,
  });
  const out = { breakdown: empty(), collate: empty(), total: empty() };
  for (const call of calls) {
    for (const t of [out[call.pass], out.total]) {
      t.calls++;
      t.usage = addUsage(t.usage, call.usage);
      t.cost = addCost(t.cost, call.cost ?? { ...zeroCost(), partial: true });
      t.max_output = Math.max(t.max_output, call.usage?.output_tokens ?? 0);
    }
  }
  return out;
}

/** One pass as a line: its calls, tokens and price. */
export function passLine(name: string, t: PassTotal): string {
  const n = (v: number | null) => v === null ? "?" : String(v);
  return `${name.padEnd(9)} ${String(t.calls).padStart(2)} calls  ` +
    `in=${n(t.usage.input_tokens)} out=${n(t.usage.output_tokens)} ` +
    `cache_read=${n(t.usage.cache_read_tokens)} ` +
    `cache_write=${n(t.usage.cache_write_tokens)}  ` +
    `${usd(t.cost.usd_total)}${t.cost.partial ? " (at least)" : ""}`;
}

/**
 * The subscription runs of the same case, model and effort, priced as they
 * were recorded: the mean of each run's low and high (a reported total
 * priced all as input, then all as output), or of its exact total.
 */
export function subscriptionRange(
  infos: Pick<RunInfo, "cost" | "live">[],
): { runs: number; low: number; high: number } | null {
  const priced = infos.filter((i) => !i.live && i.cost).map((i) => {
    const c = i.cost as {
      usd_low?: number;
      usd_high?: number;
      usd_total?: number;
    };
    return c.usd_total !== undefined
      ? [c.usd_total, c.usd_total]
      : c.usd_low !== undefined && c.usd_high !== undefined
      ? [c.usd_low, c.usd_high]
      : null;
  }).filter((p): p is number[] => p !== null);
  if (priced.length === 0) return null;
  const mean = (k: 0 | 1) =>
    priced.reduce((a, p) => a + p[k], 0) / priced.length;
  return { runs: priced.length, low: mean(0), high: mean(1) };
}

async function savedSubscriptionRuns(
  caseId: string,
  model: string,
  effort: string,
): Promise<RunInfo[]> {
  const out: RunInfo[] = [];
  const stem = new RegExp(`^${model}-${effort}-(\\d+)$`);
  try {
    for await (const e of Deno.readDir(new URL(`${caseId}/`, RUNS))) {
      if (!stem.test(e.name)) continue;
      try {
        out.push(
          JSON.parse(
            await Deno.readTextFile(
              new URL(`${caseId}/${e.name}/run.json`, RUNS),
            ),
          ),
        );
      } catch {
        // a run without its run.json is not one to compare against
      }
    }
  } catch (e) {
    if (!(e instanceof Deno.errors.NotFound)) throw e;
  }
  return out;
}

// --- The collation loop ------------------------------------------------------

/** How a run's collation ended. */
export type LoopOutcome =
  | "submitted"
  | "turn_cap"
  | "spend_cap"
  | "refusal"
  | "ended"
  | "needs_person";

export interface LoopDeps {
  /** One turn: the conversation and its round, as the app sends them. */
  collate(messages: FeastMessage[], round: number): Promise<FeastReply>;
  /** Answers one tool call as the app would. */
  runTool(name: string, input: unknown): Promise<ToolOutcome>;
  /** Turns a round. */
  turnCap: number;
  /** How many times *Keep planning* is tapped at a round's cap; 0 when
   *  missing. */
  keepPlanning?: number;
  /** Told when *Keep planning* starts the next round. */
  onRound?(round: number): void;
  /** True once no further call may be made. */
  overBudget(): boolean;
}

/**
 * The app's side of the collation: send the conversation, run every tool the
 * agent called, send all their results back in one turn, and go again. It
 * stops after a plan is submitted (no call is spent on the agent's last
 * words), at a round's turn cap as the door counts it once *Keep planning* is
 * used up, when the spend guard trips, on a refusal, on a turn that calls no
 * tool, or on a question the script cannot answer. *Keep planning* carries on
 * the same conversation in the next round.
 */
export async function collationLoop(
  firstTurn: string,
  deps: LoopDeps,
): Promise<
  { messages: FeastMessage[]; outcome: LoopOutcome; round: number }
> {
  const messages: FeastMessage[] = [{ role: "user", content: firstTurn }];
  let round = 1;
  const done = (outcome: LoopOutcome) => ({ messages, outcome, round });
  while (true) {
    if (assistantTurns(messages) >= turnCapFor(round, deps.turnCap)) {
      if (round > (deps.keepPlanning ?? 0)) return done("turn_cap");
      round++;
      deps.onRound?.(round);
      continue;
    }
    if (deps.overBudget()) return done("spend_cap");
    const reply = await deps.collate(messages, round);
    if (reply.stop_reason === "refusal") return done("refusal");
    messages.push({ role: "assistant", content: reply.content });
    const calls = reply.content.filter((b) => b.type === "tool_use");
    if (calls.length === 0) return done("ended");
    const results: FeastBlock[] = [];
    let submitted = false;
    for (const call of calls) {
      const out = await deps.runTool(String(call.name), call.input);
      if ("pending" in out) return done("needs_person");
      results.push({
        type: "tool_result",
        tool_use_id: String(call.id),
        content: JSON.stringify(out.result),
      });
      const ok = (out.result as { ok?: unknown } | null)?.ok === true;
      if (call.name === "submit_plan" && ok) submitted = true;
    }
    messages.push({ role: "user", content: results });
    if (submitted) return done("submitted");
  }
}

/**
 * The collate request the app would send for this turn, held to the door's
 * own parse: its round bound, and its message and size caps for the round.
 * Returns the request's size in bytes, or throws with the door's 400.
 */
export function doorRequest(messages: FeastMessage[], round: number): number {
  const body = { mode: "collate", messages, round };
  const parsed = parseRequestBody(body);
  if ("error" in parsed) {
    throw new Error(`the door would refuse this turn: ${parsed.error}`);
  }
  return new TextEncoder().encode(JSON.stringify(body)).length;
}

// --- One run -----------------------------------------------------------------

async function writeJson(url: URL, value: unknown): Promise<void> {
  await Deno.writeTextFile(url, JSON.stringify(value, null, 2) + "\n");
}

/** The adapter a run drives: the live one, or a fake for a keyless check. */
export type RunAdapter = FeastAdapter & { onCall?: ProviderCallSink };

/** One whole feast through [adapter], saved, scored and priced. */
export async function oneRun(
  caseId: string,
  args: LiveArgs,
  adapter: RunAdapter,
  guard: SpendGuard,
): Promise<PassTotal> {
  const { dir, c } = await startRun(caseId, args.model, args.effort, {
    live: true,
  });
  console.log(`\n${caseId} → ${dir.pathname}`);
  const calls: CallRecord[] = [];
  let pass: CallRecord["pass"] = "breakdown";
  let label = "";
  adapter.onCall = (call) => {
    const rec = recordCall(call, pass, label);
    calls.push(rec);
    guard.add(rec.cost?.usd_total ?? 0);
    const u = rec.usage;
    console.log(
      `  ${pass} ${label}: in=${u?.input_tokens ?? "?"} ` +
        `out=${u?.output_tokens ?? "?"} ` +
        `cache_read=${u?.cache_read_tokens ?? "?"} ` +
        `cache_write=${u?.cache_write_tokens ?? "?"} ` +
        `${usd(rec.cost?.usd_total ?? NaN)} (spent ${usd(guard.spent)})`,
    );
  };

  let outcome = "";
  let messages: FeastMessage[] = [];
  let round = 1;
  let largestRequest = 0;
  try {
    for (const r of recipeTurns(c)) {
      if (guard.over) {
        outcome = "spend_cap";
        break;
      }
      label = r.dish;
      const reply = await adapter.breakdown(r.recipe, r.owed);
      if (reply.breakdown === null) {
        outcome = `refusal (breakdown of ${r.dish})`;
        break;
      }
      const saved = await callTool(dir, "breakdown", reply.breakdown);
      const result = "result" in saved
        ? saved.result as { ok?: boolean; problems?: string[] }
        : null;
      if (!result?.ok) {
        outcome = `breakdown refused: ${result?.problems?.join("; ")}`;
        break;
      }
    }
    if (outcome === "") {
      pass = "collate";
      const loop = await collationLoop(await mealTurn(dir), {
        collate: (m, r) => {
          label = `${r > 1 ? `round ${r} ` : ""}turn ${assistantTurns(m) + 1}`;
          largestRequest = Math.max(largestRequest, doorRequest(m, r));
          return adapter.collate(m);
        },
        runTool: (name, input) => callTool(dir, name, input),
        turnCap: args.turnCap,
        keepPlanning: args.keepPlanning,
        onRound: (r) =>
          console.log(`  not quite there: keep planning, round ${r}`),
        overBudget: () => guard.over,
      });
      messages = loop.messages;
      outcome = loop.outcome;
      round = loop.round;
    }
  } catch (e) {
    outcome = `error: ${e instanceof Error ? e.message : String(e)}`;
  } finally {
    adapter.onCall = undefined;
  }

  // Thinking blocks and all: what the app would hold. Local, like the run.
  await writeJson(new URL("messages.json", dir), messages);
  await writeJson(new URL("calls.json", dir), calls);
  const totals = passTotals(calls);
  const { text } = await scoreRun(dir, {
    billed: {
      outcome,
      turn_cap: args.turnCap,
      keep_planning: args.keepPlanning,
      round,
      max_usd: args.maxUsd,
      turns: assistantTurns(messages),
      largest_request_bytes: largestRequest,
      by_pass: totals,
    },
    cost: { usd_total: totals.total.cost.usd_total, by_pass: totals },
  });
  console.log(text);
  console.log(
    `outcome: ${outcome} (round ${round}; largest request ` +
      `${Math.round(largestRequest / 1024)} KB)`,
  );
  console.log(passLine("breakdown", totals.breakdown));
  console.log(passLine("collate", totals.collate));
  console.log(passLine("total", totals.total));
  console.log(
    `largest output in one call: ${totals.total.max_output} tokens ` +
      `(breakdown ${totals.breakdown.max_output}, ` +
      `collate ${totals.collate.max_output})`,
  );
  const sub = subscriptionRange(
    await savedSubscriptionRuns(caseId, args.model, args.effort),
  );
  console.log(
    sub
      ? `subscription runs (${sub.runs}, same case, model and effort): ` +
        `${usd(sub.low)}–${usd(sub.high)} a run, overstated: a total ` +
        "priced all as input, then all as output"
      : "no subscription runs of this case, model and effort to compare",
  );
  if (
    caseId === PLAN_ESTIMATE.case && args.model === PLAN_ESTIMATE.model &&
    args.effort === PLAN_ESTIMATE.effort
  ) {
    const [lo, hi] = PLAN_ESTIMATE.from_scratch;
    console.log(`the plan's estimate: ${usd(lo)}–${usd(hi)} from scratch`);
  }
  return totals.total;
}

async function main() {
  const parsed = parseLiveArgs(Deno.args);
  if ("error" in parsed) {
    console.error(`run_feast_live: ${parsed.error}`);
    Deno.exit(2);
  }
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) {
    console.error("run_feast_live: set ANTHROPIC_API_KEY — this run is paid.");
    Deno.exit(2);
  }
  const guard = new SpendGuard(parsed.maxUsd);
  const adapter = new ClaudeFeastAdapter({
    apiKey,
    model: parsed.model,
    effort: parsed.effort,
  });
  console.log(
    `${parsed.model} at ${parsed.effort}, turn cap ${parsed.turnCap} a ` +
      `round, keep planning ${parsed.keepPlanning}, ` +
      `spend cap ${usd(parsed.maxUsd)}: ${parsed.runs} run(s) of ` +
      parsed.cases.join(", "),
  );
  let total = zeroCost();
  let runs = 0;
  outer: for (const caseId of parsed.cases) {
    for (let n = 0; n < parsed.runs; n++) {
      if (guard.over) {
        console.log(`\nspend cap reached at ${usd(guard.spent)}: stopping`);
        break outer;
      }
      total = addCost(
        total,
        (await oneRun(caseId, parsed, adapter, guard)).cost,
      );
      runs++;
    }
  }
  console.log(
    `\n${runs} run(s), ${usd(total.usd_total)} in all` +
      (total.partial ? " (at least: a call went unreported)" : ""),
  );
}

if (import.meta.main) await main();
