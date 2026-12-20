// The step over fakes: a map store with the SQL's leases, a fake domain, a
// scripted model and a fake clock. What it holds: each paid answer is paid
// for once, a reply is applied once and only to the question it answers, the
// cap and the turn cap stop a run where the rulings say, a stopped or
// replaced run pays nothing, and the notices go out after their commit.

import { assert, assertEquals, assertExists, assertMatch } from "@std/assert";
import type {
  FeastAdapter,
  FeastBreakdownReply,
  FeastMessage,
  FeastReply,
} from "../_shared/feast_types.ts";
import type { FeastRunNotice } from "../_shared/feast_run_notify.ts";
import { KEY_FAILURES, type KeyFailureCode } from "../_shared/failures.ts";
import { ProviderHttpError } from "../_shared/adapters/http.ts";
import { FEAST_MAX_ROUNDS, FEAST_TURN_CAP } from "../feast/index.ts";
import {
  bundledFeastDomain,
  type FeastDomain,
  FeastUnreadable,
} from "./domain.ts";
import { FakeStore } from "./fake_store.ts";
import { GOING, REPLACEABLE } from "./run.ts";
import {
  FEAST_PLAN_MAX_ROUNDS,
  FEAST_PLAN_RETRY_MS,
  FEAST_PLAN_TURN_CAP,
  feastDayPassed,
  type FeastPlanDeps,
  feastPlanStep,
  readQuestion,
  RUN_ERRORS,
  usageUsd,
} from "./step.ts";

// --- Fakes -------------------------------------------------------------------

const hex = (s: string) =>
  [...s].map((c) => c.charCodeAt(0).toString(16)).join("").padEnd(64, "0")
    .slice(0, 64);

/** Keys a payload by its dish; a breakdown with `bad` has a problem; a plan
 *  with `ok` passes; `begin` needs every breakdown. */
const domain: FeastDomain = {
  key: (payload) => hex(String((payload as Record<string, unknown>).dish)),
  problems: (b) =>
    (b as Record<string, unknown>).bad ? ["No task covers step:1."] : [],
  check(_setup, plan) {
    const ok = (plan as Record<string, unknown> | undefined)?.ok === true;
    const value = {
      ok,
      violations: ok ? [] : [{ rule: "ovenClash", message: "Two temps." }],
      clashes: [],
    };
    return { text: JSON.stringify(value), value };
  },
  begin(_inputs, payloads, breakdowns) {
    if (breakdowns.some((b) => b == null)) {
      throw new FeastUnreadable("a breakdown is missing");
    }
    return {
      setup: { serve_at: "13:00", dishes: payloads.length },
      first_turn: "Plan these.",
    };
  },
};

/** $0.60 a call. */
const usage = {
  input_tokens: 100_000,
  output_tokens: 10_000,
  cache_read_tokens: null,
  cache_write_tokens: null,
};

type Turn = FeastReply | Error;

class ScriptedModel implements FeastAdapter {
  readonly model = "fake";
  readonly effort = "high";
  breakdowns = 0;
  turns = 0;
  seen: FeastMessage[][] = [];
  constructor(
    public script: Turn[] = [],
    public breakdownReply: (dish: string) => FeastBreakdownReply | Error =
      () => ({
        breakdown: { dish: "x", tasks: [] } as never,
        stop_reason: "end_turn",
        usage,
      }),
  ) {}
  breakdown(recipe: Record<string, unknown>) {
    this.breakdowns++;
    const r = this.breakdownReply(String(recipe.dish));
    return r instanceof Error ? Promise.reject(r) : Promise.resolve(r);
  }
  collate(messages: FeastMessage[]) {
    this.seen.push(structuredClone(messages));
    const r = this.script[this.turns++];
    if (!r) return Promise.reject(new Error("no turn scripted"));
    return r instanceof Error ? Promise.reject(r) : Promise.resolve(r);
  }
}

const ask = (id: string): FeastReply => ({
  content: [{
    type: "tool_use",
    id,
    name: "ask_cook",
    input: {
      topic: "oven",
      when: "12:50–14:00",
      question: "The oven can't be at two temperatures. Which way?",
      options: [
        // No lines: neither option is a plan, so neither names a check.
        {
          label: "All at 200°",
          description: "Everything shares 200°.",
          lines: [],
        },
        { label: "Potatoes first", description: "Then the rest.", lines: [] },
      ],
    },
  }] as never,
  stop_reason: "tool_use",
  usage,
});

const submit = (id: string, ok: boolean): FeastReply => ({
  content: [{
    type: "tool_use",
    id,
    name: "submit_plan",
    input: { plan: { ok, tasks: [{ start: "11:30" }, { start: "10:45" }] } },
  }] as never,
  stop_reason: "tool_use",
  usage,
});

const check = (id: string): FeastReply => ({
  content: [{
    type: "tool_use",
    id,
    name: "check_plan",
    input: { plan: { ok: false, tasks: [] } },
  }] as never,
  stop_reason: "tool_use",
  usage,
});

function harness(
  model: FeastAdapter | { code: KeyFailureCode } = new ScriptedModel(),
  checker: FeastDomain = domain,
) {
  const clock = { now: Date.parse("2026-12-20T09:00:00Z") };
  const store = new FakeStore(clock);
  const notices: FeastRunNotice[] = [];
  let n = 0;
  const deps: FeastPlanDeps = {
    store,
    domain: checker,
    openModel: () => Promise.resolve(model),
    notifier: {
      notify: (x) => {
        notices.push(x);
        return Promise.resolve();
      },
    },
    now: () => new Date(clock.now),
    newId: () => `00000000-0000-4000-8000-${String(++n).padStart(12, "0")}`,
  };
  /** Runs every kicked step until none is left, as `pg_net` would. */
  const pump = async (limit = 60) => {
    for (let i = 0; i < limit && store.kicks.length > 0; i++) {
      await feastPlanStep(store.kicks.shift()!, deps);
    }
  };
  return { clock, store, notices, deps, pump };
}

/** A queued run with [dishes] dish rows, as the phone writes it. */
function queue(
  h: ReturnType<typeof harness>,
  id = "run-1",
  dishes = ["potatoes", "gravy"],
  extra: Parameters<FakeStore["addRun"]>[0] = { id, feast_id: "feast-1" },
) {
  h.store.addRun({ ...extra, id, inputs: { dishes: dishes.length } });
  dishes.forEach((dish, i) => h.store.addDish(id, i, { dish, servings: 4 }));
}

// --- The whole run -----------------------------------------------------------

Deno.test("a run goes through its recipes, asks, is answered and is planned", async () => {
  const model = new ScriptedModel([ask("tu-1"), submit("tu-2", true)]);
  const h = harness(model);
  // Gravy was broken down before: it is not paid for again.
  h.store.breakdowns.set("fam-1", new Map([[hex("gravy"), { dish: "gravy" }]]));
  queue(h);
  await h.pump();

  const run = h.store.run("run-1");
  assertEquals(run.status, "asking");
  assertEquals(model.breakdowns, 1);
  assertEquals(
    h.store.dishesOf("run-1").map((d) => d.status),
    ["done", "done_before"],
  );
  assertEquals(run.question?.tool_use_id, "tu-1");
  assertEquals(run.question?.options.map((o) => o.label), [
    "All at 200°",
    "Potatoes first",
  ]);
  assertEquals(h.store.markers.get("feast-1"), "member-1");
  assertEquals(h.notices.map((x) => x.kind), ["question"]);
  assertExists(run.started_at);
  assertExists(run.planning_started_at);
  assertEquals(run.setup, { serve_at: "13:00", dishes: 2 });

  // Answered on another phone.
  h.store.reply("run-1", {
    kind: "answer",
    tool_use_id: "tu-1",
    answer: "All at 200°",
    member_id: "member-2",
    round: null,
  });
  await h.pump();

  const done = h.store.run("run-1");
  assertEquals(done.status, "ready");
  // The answer carries its question's stretch, for the next sheet's
  // Settled card.
  assertEquals(done.answers, [{
    tool_use_id: "tu-1",
    topic: "oven",
    when: "12:50–14:00",
    answer: "All at 200°",
    member_id: "member-2",
  }]);
  // The second turn was sent the answer as the tool's result.
  const sent = model.seen[1];
  assertEquals(sent.length, 3);
  assertEquals(
    JSON.stringify(sent[2].content),
    JSON.stringify([{
      type: "tool_result",
      tool_use_id: "tu-1",
      content: JSON.stringify({ answer: "All at 200°" }),
    }]),
  );
  // One breakdown and two turns: $1.80, kept on the plan.
  assertEquals(Math.round(done.spent_usd * 100), 180);
  const plan = h.store.plans.get("feast-1")!;
  assertEquals(Math.round(plan.spentUsd * 100), 180);
  assertEquals(plan.clashes, null);
  assertEquals(plan.plannedBy, "member-1");
  assertEquals(h.store.markers.has("feast-1"), false);
  assertEquals(
    h.notices.map((x) => x.kind),
    ["question", "planned"],
  );
  const planned = h.notices[1];
  assert(planned.kind === "planned");
  assertEquals(planned.startAt, "10:45");
  assertEquals(planned.eatAt, "13:00");
  assertEquals(
    (h.store.messages.get("run-1") ?? []).map((m) => `${m.seq}${m.role[0]}`),
    ["0u", "1a", "2u", "3a"],
  );
});

Deno.test("a run waits for its dishes before it starts", async () => {
  const h = harness();
  h.store.addRun({ id: "run-1", feast_id: "feast-1", inputs: { dishes: 2 } });
  h.store.addDish("run-1", 0, { dish: "potatoes" });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "queued");
  assertEquals(h.store.run("run-1").attempts, 0);
});

Deno.test("two workers kicked at once: one claims, the model is called once", async () => {
  const model = new ScriptedModel([ask("tu-1")]);
  const h = harness(model);
  queue(h, "run-1", ["potatoes"]);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  await feastPlanStep("run-1", h.deps); // start
  await feastPlanStep("run-1", h.deps); // begin
  await Promise.all([
    feastPlanStep("run-1", h.deps),
    feastPlanStep("run-1", h.deps),
  ]);
  assertEquals(model.turns, 1);
  assertEquals(h.store.run("run-1").status, "asking");
});

Deno.test("a step whose lease was taken writes nothing", async () => {
  const h = harness();
  const model = new ScriptedModel();
  model.collate = () => {
    // The worker stalls past its lease; another claims the run meanwhile.
    h.clock.now += 421_000;
    h.store.runs.get("run-1")!.lease = {
      lease: "someone-else",
      until: h.clock.now + 420_000,
    };
    return Promise.resolve(submit("tu-1", true));
  };
  h.deps.openModel = () => Promise.resolve(model);
  queue(h, "run-1", ["potatoes"]);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  await h.pump();
  const run = h.store.run("run-1");
  assertEquals(run.status, "planning");
  assertEquals(run.spent_usd, 0);
  assertEquals(h.store.plans.size, 0);
});

// --- Replies -----------------------------------------------------------------

async function asking(model = new ScriptedModel([ask("tu-1")])) {
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  assertEquals(h.store.run("run-1").status, "asking");
  return { h, model };
}

Deno.test("an answer to another question is put by, unpaid", async () => {
  const { h, model } = await asking();
  h.store.reply("run-1", {
    kind: "answer",
    tool_use_id: "tu-old",
    answer: "Yes",
    member_id: null,
    round: null,
  });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "asking");
  assertEquals(model.turns, 1);
  assertEquals(h.store.replies.get("run-1")![0].applied, true);
  assertEquals(h.store.run("run-1").answers, []);
});

Deno.test("two answers to one question: the first is kept", async () => {
  const { h, model } = await asking(
    new ScriptedModel([ask("tu-1"), check("tu-2")]),
  );
  for (
    const [id, answer] of [["r-a", "All at 200°"], ["r-b", "Potatoes first"]]
  ) {
    h.store.reply("run-1", {
      id,
      kind: "answer",
      tool_use_id: "tu-1",
      answer,
      member_id: null,
      round: null,
    });
  }
  // The same reply uploaded twice is one row.
  h.store.reply("run-1", {
    id: "r-a",
    kind: "answer",
    tool_use_id: "tu-1",
    answer: "All at 200°",
    member_id: null,
    round: null,
  });
  await h.pump(4);
  const run = h.store.run("run-1");
  assertEquals(run.answers.map((a) => a.answer), ["All at 200°"]);
  assertEquals(h.store.replies.get("run-1")!.length, 2);
  assert(model.turns >= 2);
});

Deno.test("Stop planning stops it where it stands, and nothing more is paid", async () => {
  const { h, model } = await asking();
  h.store.reply("run-1", {
    kind: "stop",
    tool_use_id: null,
    answer: null,
    member_id: "member-1",
    round: null,
  });
  await h.pump();
  const run = h.store.run("run-1");
  assertEquals(run.status, "stopped");
  assertEquals(run.error, null);
  assertEquals(run.question, null);
  assertEquals(model.turns, 1);
  assertEquals(h.store.markers.has("feast-1"), false);
  assertEquals(h.notices.map((x) => x.kind), ["question", "stopped"]);
  // A later answer to the old question does nothing.
  h.store.reply("run-1", {
    kind: "answer",
    tool_use_id: "tu-1",
    answer: "All at 200°",
    member_id: null,
    round: null,
  });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "stopped");
  assertEquals(model.turns, 1);
});

Deno.test("Start over carries what the replaced run spent", async () => {
  const model = new ScriptedModel([ask("tu-1")]);
  const h = harness(model);
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  const first = h.store.run("run-1");
  assertEquals(first.status, "asking");
  // One breakdown, one turn.
  assertEquals(Math.round(first.spent_usd * 100), 120);

  // `feast_plan_start` replaces the run it names, under the feast's lock,
  // before the new one is made.
  first.status = "replaced";
  first.question = null;
  model.script.push(ask("tu-2"));
  queue(h, "run-2", ["potatoes"]);
  await h.pump();
  const second = h.store.run("run-2");
  assertEquals(Math.round(second.carried_usd * 100), 120);
  // The breakdown is the household's now: not paid for again.
  assertEquals(model.breakdowns, 1);
  assertEquals(h.store.dishesOf("run-2")[0].status, "done_before");

  // The replaced run's late reply costs nothing.
  const turns = model.turns;
  h.store.reply("run-1", {
    kind: "answer",
    tool_use_id: "tu-1",
    answer: "All at 200°",
    member_id: null,
    round: null,
  });
  await h.pump();
  assertEquals(model.turns, turns);
  assertEquals(h.store.run("run-1").status, "replaced");
});

Deno.test("a start never replaces a going run, and tidies one that ended", async () => {
  const model = new ScriptedModel([ask("tu-1"), ask("tu-2")]);
  const h = harness(model);
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  assertEquals(h.store.run("run-1").status, "asking");
  queue(h, "run-2", ["potatoes"], { id: "run-2", feast_id: "feast-1" });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "asking", "still asking");

  h.store.run("run-1").status = "not_quite";
  h.store.run("run-1").question = null;
  queue(h, "run-3", ["potatoes"], { id: "run-3", feast_id: "feast-1" });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "replaced");
});

Deno.test("REPLACEABLE holds no going status", () => {
  assertEquals(REPLACEABLE.filter((s) => GOING.includes(s)), []);
  assertEquals([...REPLACEABLE].sort(), ["capped", "not_quite", "stopped"]);
});

// --- The caps ----------------------------------------------------------------

Deno.test("at the cap the run stops, and Allow another $5 carries it on", async () => {
  const model = new ScriptedModel([check("tu-1"), check("tu-2")]);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  h.store.run("run-1").carried_usd = 4.5;
  // The start carries from earlier runs; there were none, so it is set back.
  await feastPlanStep("run-1", h.deps);
  h.store.run("run-1").carried_usd = 4.5;
  h.store.kicks.length = 0;
  h.store.kicks.push("run-1");
  await h.pump();

  let run = h.store.run("run-1");
  assertEquals(run.status, "capped");
  // It passed the cap by one call at most.
  assertEquals(model.turns, 1);
  assertEquals(run.best_violations?.[0].rule, "ovenClash");
  const capped = h.notices.at(-1)!;
  assert(capped.kind === "not_quite" && capped.capped);

  h.store.reply("run-1", {
    kind: "allow_more",
    tool_use_id: null,
    answer: null,
    member_id: null,
    round: null,
  });
  await h.pump(3);
  run = h.store.run("run-1");
  assertEquals(run.cap_usd, 10);
  // One more turn paid for; the script has no third.
  assertEquals(run.turns, 2);
});

Deno.test("Use it as it is keeps the best go with its clashes", async () => {
  const model = new ScriptedModel([submit("tu-1", false)]);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await feastPlanStep("run-1", h.deps);
  h.store.run("run-1").cap_usd = 0.5;
  await h.pump();
  assertEquals(h.store.run("run-1").status, "capped");
  h.store.reply("run-1", {
    kind: "use_as_is",
    tool_use_id: null,
    answer: null,
    member_id: null,
    round: null,
  });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "kept");
  const plan = h.store.plans.get("feast-1")!;
  assertEquals(plan.clashes, [{ rule: "ovenClash", message: "Two temps." }]);
});

Deno.test("the round's turns run out: not quite there, and Keep planning buys more", async () => {
  const script = Array.from({ length: 16 }, (_, i) => check(`tu-${i}`));
  const model = new ScriptedModel(script);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  h.store.run("run-1").cap_usd = 100;
  await feastPlanStep("run-1", h.deps);
  h.store.run("run-1").cap_usd = 100;
  await h.pump(100);
  assertEquals(h.store.run("run-1").status, "not_quite");
  assertEquals(model.turns, FEAST_PLAN_TURN_CAP);

  // A Keep planning for a round already over is put by.
  h.store.reply("run-1", {
    kind: "keep_planning",
    tool_use_id: null,
    answer: null,
    member_id: null,
    round: 0,
  });
  await h.pump(2);
  assertEquals(h.store.run("run-1").status, "not_quite");
  h.store.reply("run-1", {
    kind: "keep_planning",
    tool_use_id: null,
    answer: null,
    member_id: null,
    round: 1,
  });
  await h.pump(3);
  assertEquals(h.store.run("run-1").round, 2);
  assertEquals(h.store.run("run-1").turns, FEAST_PLAN_TURN_CAP + 1);
});

Deno.test("the step's caps are the relay's", () => {
  assertEquals(FEAST_PLAN_TURN_CAP, FEAST_TURN_CAP);
  assertEquals(FEAST_PLAN_MAX_ROUNDS, FEAST_MAX_ROUNDS);
});

// --- Failures ----------------------------------------------------------------

Deno.test("no key: the run stops with the key's own words", async () => {
  const h = harness({ code: "no_key" });
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  const run = h.store.run("run-1");
  assertEquals(run.status, "stopped");
  assertEquals(run.error, {
    message: KEY_FAILURES.no_key.error,
    code: "no_key",
  });
});

Deno.test("a call that fails is tried again in a minute, three times, then stops", async () => {
  const model = new ScriptedModel([
    new Error("socket hang up"),
    new Error("socket hang up"),
    new Error("socket hang up"),
  ]);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  assertEquals(model.turns, 1);
  assertEquals(h.store.run("run-1").status, "planning");
  // Kicked again before the minute: the hold refuses it.
  await feastPlanStep("run-1", h.deps);
  assertEquals(model.turns, 1);
  for (let i = 0; i < 3; i++) {
    h.clock.now += FEAST_PLAN_RETRY_MS;
    await feastPlanStep("run-1", h.deps);
  }
  const run = h.store.run("run-1");
  assertEquals(model.turns, 3);
  assertEquals(run.status, "stopped");
  assertEquals(run.error?.message, RUN_ERRORS.unreachable);

  // Try again starts the count afresh.
  model.script.push(ask("tu-9"));
  h.store.reply("run-1", {
    kind: "try_again",
    tool_use_id: null,
    answer: null,
    member_id: null,
    round: null,
  });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "asking");
});

Deno.test("a busy key is tried again; its words are kept if the tries run out", async () => {
  const busy = new ProviderHttpError("Claude", 529, "overloaded");
  const model = new ScriptedModel([busy, busy, busy]);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  for (let i = 0; i < 3; i++) {
    h.clock.now += FEAST_PLAN_RETRY_MS;
    await feastPlanStep("run-1", h.deps);
  }
  assertEquals(h.store.run("run-1").error?.code, "busy");
  assertEquals(h.store.run("run-1").status, "stopped");
});

Deno.test("a refusal stops the run, and what it cost is counted", async () => {
  const model = new ScriptedModel([{
    content: [],
    stop_reason: "refusal",
    usage,
  }]);
  const h = harness(model);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  const run = h.store.run("run-1");
  assertEquals(run.status, "stopped");
  assertEquals(run.error?.message, RUN_ERRORS.refused);
  assertEquals(Math.round(run.spent_usd * 100), 60);
});

Deno.test("a breakdown that misses the recipe stops the run in words", async () => {
  const model = new ScriptedModel([], () => ({
    breakdown: { bad: true } as never,
    stop_reason: "end_turn",
    usage,
  }));
  const h = harness(model);
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  const run = h.store.run("run-1");
  assertEquals(run.status, "stopped");
  assertMatch(
    run.error!.message,
    /^The breakdown of potatoes missed the recipe/,
  );
  assertEquals(Math.round(run.spent_usd * 100), 60);
  assertEquals(h.store.breakdowns.get("fam-1")?.size ?? 0, 0);
});

Deno.test("three recipes at once, never a fourth", async () => {
  let live = 0;
  let most = 0;
  const h = harness();
  const model = new ScriptedModel([ask("tu-1")]);
  model.breakdown = async (recipe) => {
    live++;
    most = Math.max(most, live);
    await new Promise((r) => setTimeout(r, 1));
    live--;
    return {
      breakdown: { dish: String(recipe.dish), tasks: [] } as never,
      stop_reason: "end_turn",
      usage,
    };
  };
  h.deps.openModel = () => Promise.resolve(model);
  queue(h, "run-1", ["a", "b", "c", "d", "e"]);
  await h.pump();
  assertEquals(most, 3);
  assertEquals(h.store.run("run-1").status, "asking");
  assertEquals(h.store.breakdowns.get("fam-1")!.size, 5);
});

// --- The day and the reminder ------------------------------------------------

Deno.test("a question waits; an hour on it is reminded of once", async () => {
  const { h } = await asking();
  h.clock.now += 59 * 60_000;
  await feastPlanStep("run-1", h.deps);
  assertEquals(h.notices.map((x) => x.kind), ["question"]);
  h.clock.now += 2 * 60_000;
  await feastPlanStep("run-1", h.deps);
  await feastPlanStep("run-1", h.deps);
  assertEquals(h.notices.map((x) => x.kind), ["question", "reminder"]);
  assertExists(h.store.run("run-1").reminded_at);
  assertEquals(h.store.run("run-1").status, "asking");
});

Deno.test("a feast whose day has passed is planned no further", async () => {
  const model = new ScriptedModel();
  const h = harness(model);
  h.store.addRun(
    { id: "run-1", feast_id: "feast-1", inputs: { dishes: 1 } },
    "2026-12-18",
  );
  h.store.addDish("run-1", 0, { dish: "potatoes" });
  await h.pump();
  assertEquals(h.store.run("run-1").status, "stopped");
  assertEquals(model.breakdowns, 0);
});

Deno.test("the day has passed two days after it, at midnight UTC", () => {
  assertEquals(
    feastDayPassed("2026-12-20", new Date("2026-12-21T23:59:00Z")),
    false,
  );
  assertEquals(
    feastDayPassed("2026-12-20", new Date("2026-12-22T00:00:00Z")),
    true,
  );
});

// --- Pieces ------------------------------------------------------------------

Deno.test("usage is priced at the pinned model's rates", () => {
  assertEquals(
    usageUsd({
      input_tokens: 1_000_000,
      output_tokens: 1_000_000,
      cache_read_tokens: 1_000_000,
      cache_write_tokens: 1_000_000,
    }),
    4 + 20 + 0.2 + 5,
  );
  assertEquals(usageUsd({ input_tokens: null }), 0);
});

Deno.test("a question keeps its stretch and each option's lines", () => {
  assertEquals(
    readQuestion({
      topic: "oven",
      when: " 12:50–14:00 ",
      question: "Which plan for the oven?",
      options: [
        {
          label: "All at 200°",
          description: "On at 12:40.",
          lines: [" a ", ""],
        },
        { label: "Up to 220° at 13:50", description: "" },
      ],
    }),
    {
      question: {
        topic: "oven",
        when: "12:50–14:00",
        question: "Which plan for the oven?",
        options: [
          { label: "All at 200°", description: "On at 12:40.", lines: ["a"] },
          { label: "Up to 220° at 13:50", description: "", lines: [] },
        ],
      },
    },
  );
});

Deno.test("a question with too few options is sent back, not asked", () => {
  assertEquals(
    readQuestion({ question: "Which?", options: [{ label: "One" }] }),
    { error: "input.options: give 2 to 4" },
  );
});

// --- Check by patch ----------------------------------------------------------

const christmas = JSON.parse(
  await Deno.readTextFile(
    new URL(
      "../_shared/prompts/__fixtures__/feast_christmas.json",
      import.meta.url,
    ),
  ),
) as {
  setup: Record<string, unknown>;
  plans: Record<string, { tasks: Record<string, unknown>[] }>;
};

/** The real checker, on the Christmas fixture's setup. */
const christmasDomain: FeastDomain = {
  ...domain,
  check: bundledFeastDomain.check,
  begin: () => ({ setup: christmas.setup, first_turn: "Plan these." }),
};

/** The tasks of [to] that are new or differ from [from]'s. */
function changed(from: string, to: string): Record<string, unknown>[] {
  const before = new Map(
    christmas.plans[from].tasks.map((t) => [t.id, JSON.stringify(t)]),
  );
  return christmas.plans[to].tasks.filter((t) =>
    before.get(String(t.id)) !== JSON.stringify(t)
  );
}

const reply = (
  ...calls: { id: string; name: string; input: unknown }[]
): FeastReply => ({
  content: calls.map((c) => ({ type: "tool_use", ...c })) as never,
  stop_reason: "tool_use",
  usage,
});

/** Each tool result of the user turn at [seq], read. */
function resultsAt(
  h: ReturnType<typeof harness>,
  seq: number,
): Record<string, unknown>[] {
  const m = (h.store.messages.get("run-1") ?? []).find((m) => m.seq === seq)!;
  return (m.content as { content: string }[]).map((b) => JSON.parse(b.content));
}

async function christmasRun(script: Turn[]) {
  const model = new ScriptedModel(script);
  const h = harness(model, christmasDomain);
  h.store.breakdowns.set(
    "fam-1",
    new Map([[hex("potatoes"), { dish: "potatoes" }]]),
  );
  queue(h, "run-1", ["potatoes"]);
  await h.pump();
  return { h, model };
}

Deno.test("check by patch: the whole draft once, two patches, a question by its checks, a submit by id", async () => {
  const { h, model } = await christmasRun([
    reply({
      id: "tu-1",
      name: "check_plan",
      input: { plan: christmas.plans.at_recipe },
    }),
    reply({
      id: "tu-2",
      name: "check_plan",
      input: { base: "c1", upsert: changed("at_recipe", "all_200") },
    }),
    reply({
      id: "tu-3",
      name: "check_plan",
      input: { base: "c2", upsert: changed("all_200", "then_220") },
    }),
    reply({
      id: "tu-4",
      name: "ask_cook",
      input: {
        topic: "oven",
        when: "12:50–14:00",
        question: "Which plan for the oven?",
        options: [
          {
            label: "All at 200°",
            description: "Oven on 200° from 12:40.",
            lines: [],
            check: "c2",
          },
          {
            label: "200°, then 220°",
            description: "Up to 220° at 13:50.",
            lines: [],
            check: "c3",
          },
        ],
      },
    }),
    reply({ id: "tu-5", name: "submit_plan", input: { check: "c2" } }),
  ]);

  // The draft: c1, both stretches. Each patch: the next id, and it passes.
  const [c1] = resultsAt(h, 2);
  assertEquals(c1.check, "c1");
  assertEquals(c1.ok, false);
  assertEquals(
    (c1.clashes as { when: string }[]).map((c) => c.when),
    ["11:45–12:15", "12:50–14:00"],
  );
  assertEquals(resultsAt(h, 4)[0].check, "c2");
  assertEquals(resultsAt(h, 4)[0].ok, true);
  assertEquals(resultsAt(h, 6)[0].check, "c3");
  assertEquals(resultsAt(h, 6)[0].ok, true);
  // Each patch sent only what changed.
  assert(changed("at_recipe", "all_200").length < 10);

  const run = h.store.run("run-1");
  assertEquals(run.status, "asking");
  // The sheet's question is as before: no check on it.
  assertEquals(
    run.question?.options.map((o) => Object.keys(o).sort()),
    [["description", "label", "lines"], ["description", "label", "lines"]],
  );

  h.store.reply("run-1", {
    kind: "answer",
    tool_use_id: "tu-4",
    answer: "All at 200°",
    member_id: "member-2",
    round: null,
  });
  await h.pump();

  // The answer names the plan the cook picked.
  assertEquals(resultsAt(h, 8), [{ answer: "All at 200°", check: "c2" }]);
  const done = h.store.run("run-1");
  assertEquals(done.status, "ready");
  assertEquals(model.turns, 5);
  // Exactly the checked plan is kept: all_200, task for task.
  assertEquals(h.store.plans.get("feast-1")!.plan, christmas.plans.all_200);
  assertEquals(done.best_plan, christmas.plans.all_200);
});

Deno.test("a bad base, an unknown task or an unknown submit id is sent back, and the run goes on", async () => {
  const { h } = await christmasRun([
    reply(
      { id: "tu-1", name: "check_plan", input: { base: "c1", remove: [] } },
      {
        id: "tu-2",
        name: "check_plan",
        input: { plan: christmas.plans.all_200 },
      },
      { id: "tu-3", name: "check_plan", input: { base: "c1", remove: ["x"] } },
      { id: "tu-4", name: "submit_plan", input: { check: "c5" } },
    ),
    reply({ id: "tu-5", name: "submit_plan", input: { check: "c1" } }),
  ]);
  assertEquals(resultsAt(h, 2), [
    {
      ok: false,
      error: 'input.base: no check "c1"; there is no check yet: send the ' +
        "whole plan",
    },
    { check: "c1", ok: true, violations: [], clashes: [] },
    { ok: false, error: "input.remove[0]: no task x in c1" },
    { ok: false, error: 'input.check: no check "c5"; the latest is c1' },
  ]);
  assertEquals(h.store.run("run-1").status, "ready");
  assertEquals(h.store.plans.get("feast-1")!.plan, christmas.plans.all_200);
});

Deno.test("a submit by id still has to pass", async () => {
  const { h } = await christmasRun([
    reply({
      id: "tu-1",
      name: "check_plan",
      input: { plan: christmas.plans.at_recipe },
    }),
    reply({ id: "tu-2", name: "submit_plan", input: { check: "c1" } }),
  ]);
  const [refused] = resultsAt(h, 4);
  assertEquals(refused.check, "c1");
  assertEquals(refused.ok, false);
  const run = h.store.run("run-1");
  assertEquals(run.status, "planning");
  assertEquals(h.store.plans.size, 0);
  assertEquals(run.best_plan, christmas.plans.at_recipe);
});

Deno.test("an option naming a check that was never run is sent back, not asked", async () => {
  const bad = ask("tu-2");
  const input = (bad.content[0] as unknown as { input: { options: unknown[] } })
    .input;
  input.options = input.options.map((o, n) => ({
    ...o as object,
    check: `c${n + 1}`,
  }));
  const { h } = await christmasRun([
    reply({
      id: "tu-1",
      name: "check_plan",
      input: { plan: christmas.plans.all_200 },
    }),
    bad,
  ]);
  assertEquals(resultsAt(h, 4), [
    { error: 'input.options[1].check: no check "c2"; the latest is c1' },
  ]);
  assertEquals(h.store.run("run-1").status, "planning");
  assertEquals(h.store.run("run-1").question, null);
});

/** An oven question whose options name [checks]: whole plans, with lines. */
const ovenQuestion = (id: string, checks: [string, string]) =>
  reply({
    id,
    name: "ask_cook",
    input: {
      topic: "oven",
      when: "12:50–14:00",
      question: "Which plan for the oven?",
      options: [
        {
          label: "All at 200°",
          description: "Oven on 200° from 12:40.",
          lines: ["Stuffing · 13:35–14:00 · 200° for 25 min"],
          check: checks[0],
        },
        {
          label: "200°, then 220°",
          description: "Up to 220° at 13:50.",
          lines: ["Yorkshires · 13:25–14:00 · last 10 at their own 220°"],
          check: checks[1],
        },
      ],
    },
  });

Deno.test("a question whose option's plan has not passed is refused, and the run goes on", async () => {
  const { h } = await christmasRun([
    reply({
      id: "tu-1",
      name: "check_plan",
      input: { plan: christmas.plans.at_recipe },
    }),
    // c1, the draft at every recipe's figure, clashes: it cannot be offered.
    ovenQuestion("tu-2", ["c1", "c1"]),
    reply({
      id: "tu-3",
      name: "check_plan",
      input: { base: "c1", upsert: changed("at_recipe", "all_200") },
    }),
    // An option with lines and no check is a plan nobody checked.
    ovenQuestion("tu-4", ["c2", ""]),
  ]);
  assertEquals(resultsAt(h, 4), [{
    error: "input.options[0].check: c1 did not pass; fix the plan, check it " +
      "again, and offer only plans that pass",
  }]);
  assertEquals(resultsAt(h, 8), [{
    error: "input.options[1].check: this option is a plan; check it, and " +
      "give the id of a check that passed",
  }]);
  const run = h.store.run("run-1");
  assertEquals(run.question, null);
  assertEquals(h.notices.filter((n) => n.kind === "question"), []);
  assertEquals(run.status, "planning");
});
