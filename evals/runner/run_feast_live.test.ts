// The paid check's pure parts, keyless: its arguments, the spend guard, the
// pricing of billed usage, and the collation loop over a fake model and fake
// tools. The run itself is paid and never runs here.

import { assert, assertAlmostEquals, assertEquals } from "@std/assert";
import type {
  FeastBlock,
  FeastReply,
} from "../../supabase/functions/_shared/feast_types.ts";
import type { ProviderCall } from "../../supabase/functions/_shared/types.ts";
import {
  FEAST_MAX_ROUNDS,
  FEAST_TURN_CAP,
  MAX_COLLATE_BYTES,
} from "../../supabase/functions/feast/index.ts";
import {
  type CallRecord,
  collationLoop,
  DEFAULT_MAX_USD,
  doorRequest,
  type LoopDeps,
  parseLiveArgs,
  passLine,
  passTotals,
  recordCall,
  SpendGuard,
  subscriptionRange,
} from "./run_feast_live.ts";
import type { ToolOutcome } from "./feast_run.ts";

// --- Arguments ---------------------------------------------------------------

Deno.test("args — the defaults are the door's pin, one run and a $5 cap", () => {
  const a = parseLiveArgs(["--case", "christmas"]);
  assert(!("error" in a));
  assertEquals(a, {
    cases: ["christmas"],
    model: "claude-opus-5-5",
    effort: "high",
    runs: 1,
    maxUsd: DEFAULT_MAX_USD,
    turnCap: FEAST_TURN_CAP,
    keepPlanning: 0,
  });
  assertEquals(DEFAULT_MAX_USD, 5);
});

Deno.test("args — cases repeat or come as a list; every flag is read", () => {
  const a = parseLiveArgs([
    "--case",
    "christmas",
    "--case",
    "sunday-roast,weeknight",
    "--model",
    "claude-sonnet-5-5",
    "--effort",
    "medium",
    "--runs",
    "3",
    "--max-usd",
    "8.5",
    "--turn-cap",
    "10",
    "--keep-planning",
    "2",
  ]);
  assert(!("error" in a));
  assertEquals(a.cases, ["christmas", "sunday-roast", "weeknight"]);
  assertEquals(
    [a.model, a.effort, a.runs, a.maxUsd, a.turnCap, a.keepPlanning],
    ["claude-sonnet-5-5", "medium", 3, 8.5, 10, 2],
  );
});

Deno.test("args — what cannot run is refused before any call", () => {
  for (
    const bad of [
      [],
      ["--case"],
      ["--case", "christmas", "--effort", "extreme"],
      ["--case", "christmas", "--runs", "0"],
      ["--case", "christmas", "--max-usd", "-1"],
      ["--case", "christmas", "--max-usd", "free"],
      ["--case", "../etc"],
      ["--case", "christmas", "--model", "claude-unpriced-9"],
      ["--case", "christmas", "--colour", "red"],
      // More turns than the door holds a round: Keep planning is the way.
      ["--case", "christmas", "--turn-cap", String(FEAST_TURN_CAP + 1)],
      ["--case", "christmas", "--keep-planning", "-1"],
      ["--case", "christmas", "--keep-planning", "1.5"],
      ["--case", "christmas", "--keep-planning", String(FEAST_MAX_ROUNDS)],
    ]
  ) {
    assert("error" in parseLiveArgs(bad), JSON.stringify(bad));
  }
});

// --- Spend -------------------------------------------------------------------

function call(
  usage: Partial<ProviderCall["usage"] & object>,
  model = "claude-opus-5-5",
): ProviderCall {
  return {
    provider: "claude-feast",
    model,
    op: "collate",
    usage: {
      input_tokens: null,
      output_tokens: null,
      cache_read_tokens: null,
      cache_write_tokens: null,
      reasoning_tokens: null,
      total_tokens: null,
      ...usage,
    },
    latency_ms: 1000,
    raw: { stop_reason: "tool_use" },
  };
}

Deno.test("pricing — each billed count at Opus 5.5's rates", () => {
  const rec = recordCall(
    call({
      input_tokens: 1_000_000,
      output_tokens: 1_000_000,
      cache_read_tokens: 1_000_000,
      cache_write_tokens: 1_000_000,
    }),
    "collate",
    "turn 1",
  );
  assertEquals(rec.stop_reason, "tool_use");
  // $4 in, $20 out, $0.20 cache read, $5 cache write, per million.
  assertAlmostEquals(rec.cost!.usd_input, 4);
  assertAlmostEquals(rec.cost!.usd_output, 20);
  assertAlmostEquals(rec.cost!.usd_cache_read, 0.2);
  assertAlmostEquals(rec.cost!.usd_cache_write, 5);
  assertAlmostEquals(rec.cost!.usd_total, 29.2);
  assertEquals(rec.cost!.partial, false);
});

Deno.test("pricing — a plausible turn: cached thread, thinking-heavy output", () => {
  const rec = recordCall(
    call({
      input_tokens: 300,
      output_tokens: 12_000,
      cache_read_tokens: 20_000,
      cache_write_tokens: 4_000,
    }),
    "collate",
    "turn 3",
  );
  // 0.0012 + 0.24 + 0.004 + 0.02
  assertAlmostEquals(rec.cost!.usd_total, 0.2652, 1e-9);
});

Deno.test("pricing — passes sum apart and together, with the largest output", () => {
  const calls: CallRecord[] = [
    recordCall(
      call({
        input_tokens: 5_000,
        output_tokens: 8_000,
        cache_read_tokens: 0,
        cache_write_tokens: 2_000,
      }),
      "breakdown",
      "nut-roast",
    ),
    recordCall(
      call({
        input_tokens: 4_000,
        output_tokens: 6_000,
        cache_read_tokens: 2_000,
        cache_write_tokens: 0,
      }),
      "breakdown",
      "gravy",
    ),
    recordCall(
      call({
        input_tokens: 100,
        output_tokens: 20_000,
        cache_read_tokens: 30_000,
        cache_write_tokens: 3_000,
      }),
      "collate",
      "turn 1",
    ),
  ];
  const t = passTotals(calls);
  assertEquals(t.breakdown.calls, 2);
  assertEquals(t.collate.calls, 1);
  assertEquals(t.total.calls, 3);
  assertEquals(t.breakdown.usage.output_tokens, 14_000);
  assertEquals(t.total.usage.cache_read_tokens, 32_000);
  assertEquals(t.breakdown.max_output, 8_000);
  assertEquals(t.total.max_output, 20_000);
  assertAlmostEquals(
    t.total.cost.usd_total,
    t.breakdown.cost.usd_total + t.collate.cost.usd_total,
  );
  // 9k in $0.036 · 14k out $0.28 · 2k read $0.0004 · 2k write $0.01
  assertAlmostEquals(t.breakdown.cost.usd_total, 0.3264, 1e-9);
  assert(passLine("breakdown", t.breakdown).includes("$0.3264"));
});

Deno.test("pricing — an unreported count makes the total a lower bound", () => {
  const t = passTotals([
    recordCall(call({ input_tokens: 10, output_tokens: 10 }), "collate", "t"),
  ]);
  assert(t.total.cost.partial);
  assert(passLine("total", t.total).includes("(at least)"));
});

Deno.test("spend guard — trips once the spend passes the cap, not at it", () => {
  const g = new SpendGuard(5);
  g.add(2.5);
  g.add(2.5);
  assertEquals(g.over, false);
  g.add(0.01);
  assertEquals(g.over, true);
});

Deno.test("subscription runs — priced as recorded, paid runs left out", () => {
  assertEquals(subscriptionRange([]), null);
  const r = subscriptionRange([
    { cost: { usd_low: 0.4, usd_high: 2.0 } },
    { cost: { usd_low: 0.6, usd_high: 3.0 } },
    { cost: { usd_total: 1.5 } },
    { cost: { usd_total: 99 }, live: true },
    { cost: { usd: null } },
    {},
  ]);
  assertEquals(r?.runs, 3);
  assertAlmostEquals(r!.low, (0.4 + 0.6 + 1.5) / 3);
  assertAlmostEquals(r!.high, (2.0 + 3.0 + 1.5) / 3);
});

// --- The collation loop ------------------------------------------------------

const USAGE = {
  input_tokens: 1,
  output_tokens: 1,
  cache_read_tokens: 0,
  cache_write_tokens: 0,
};

let ids = 0;
const use = (name: string, input: unknown = {}): FeastBlock => ({
  type: "tool_use",
  id: `toolu_${++ids}`,
  name,
  input,
});
const turn = (...content: FeastBlock[]): FeastReply => ({
  content: [{ type: "thinking", thinking: "", signature: "s" }, ...content],
  stop_reason: content.some((b) => b.type === "tool_use")
    ? "tool_use"
    : "end_turn",
  usage: USAGE,
});

/** A model that plays `turns` in order, and tools that answer by name. */
function fakes(
  turns: FeastReply[],
  answers: Record<string, ToolOutcome> = {},
  opts: { turnCap?: number; keepPlanning?: number; over?: () => boolean } = {},
) {
  const sent: number[] = [];
  const rounds: number[] = [];
  const ran: string[] = [];
  const deps: LoopDeps = {
    collate: (m, round) => {
      sent.push(m.length);
      rounds.push(round);
      const next = turns.shift();
      if (!next) throw new Error("the model was called past the script");
      return Promise.resolve(next);
    },
    runTool: (name) => {
      ran.push(name);
      return Promise.resolve(answers[name] ?? { result: { ok: true } });
    },
    turnCap: opts.turnCap ?? FEAST_TURN_CAP,
    keepPlanning: opts.keepPlanning,
    overBudget: opts.over ?? (() => false),
  };
  return { deps, sent, rounds, ran };
}

Deno.test("loop — ask, check, submit: done after the submit, no call for last words", async () => {
  const f = fakes(
    [
      turn(use("ask_cook")),
      turn({ type: "text", text: "Checking." }, use("check_plan")),
      turn(use("submit_plan")),
    ],
    {
      ask_cook: { result: { answer: "One oven" } },
      check_plan: { result: { ok: true, violations: [] } },
      submit_plan: { result: { ok: true, violations: [], saved: true } },
    },
  );
  const { messages, outcome } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "submitted");
  assertEquals(f.ran, ["ask_cook", "check_plan", "submit_plan"]);
  // The conversation grows by two each round and is sent whole.
  assertEquals(f.sent, [1, 3, 5]);
  assertEquals(messages.length, 7);
  // Thinking blocks are replayed as they came.
  assertEquals((messages[1].content as FeastBlock[])[0].signature, "s");
  const last = messages[6].content as FeastBlock[];
  assertEquals(last[0].type, "tool_result");
  assertEquals(JSON.parse(String(last[0].content)).saved, true);
});

Deno.test("loop — several calls in one turn get all their results in one message", async () => {
  const a = use("check_plan");
  const b = use("ask_cook");
  const f = fakes([turn(a, b), turn({ type: "text", text: "Bye." })]);
  const { messages, outcome } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "ended");
  const results = messages[2].content as FeastBlock[];
  assertEquals(results.map((r) => r.tool_use_id), [a.id, b.id]);
});

Deno.test("loop — a refused submit keeps going; the turn cap stops it without a call", async () => {
  const refused = {
    result: { ok: false, violations: [{ rule: "r", message: "m" }] },
  };
  const f = fakes(
    [turn(use("submit_plan")), turn(use("submit_plan")), turn(use("x"))],
    { submit_plan: refused },
    { turnCap: 2 },
  );
  const { messages, outcome, round } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "turn_cap");
  assertEquals(round, 1);
  // Two turns spent, the third never asked for.
  assertEquals(f.sent.length, 2);
  assertEquals(f.rounds, [1, 1]);
  assertEquals(messages.length, 5);
});

Deno.test("loop — Keep planning carries the same conversation into the next round", async () => {
  const refused = {
    result: { ok: false, violations: [{ rule: "r", message: "m" }] },
  };
  const f = fakes(
    [
      turn(use("submit_plan")),
      turn(use("submit_plan")),
      turn(use("submit_plan")),
      turn(use("submit_plan")),
      turn(use("submit_plan")),
    ],
    { submit_plan: refused },
    { turnCap: 2, keepPlanning: 1 },
  );
  const started: number[] = [];
  f.deps.onRound = (r) => started.push(r);
  const { outcome, round } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "turn_cap");
  // Round 1's two turns, then round 2's two, the whole thread sent each time.
  assertEquals(f.rounds, [1, 1, 2, 2]);
  assertEquals(f.sent, [1, 3, 5, 7]);
  assertEquals(started, [2]);
  assertEquals(round, 2);
});

Deno.test("loop — a plan that passes in a later round is submitted there", async () => {
  const refused = {
    result: { ok: false, violations: [{ rule: "r", message: "m" }] },
  };
  let submits = 0;
  const f = fakes(
    [turn(use("submit_plan")), turn(use("submit_plan"))],
    {},
    { turnCap: 1, keepPlanning: 3 },
  );
  f.deps.runTool = () =>
    Promise.resolve(
      ++submits < 2 ? refused : { result: { ok: true, saved: true } },
    );
  const { outcome, round } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "submitted");
  assertEquals(round, 2);
  assertEquals(f.rounds, [1, 2]);
});

Deno.test("door — each turn is held to the door's parse for its round", () => {
  const thread = (turns: number) => {
    const m: { role: "user" | "assistant"; content: string }[] = [{
      role: "user",
      content: "{meal}",
    }];
    for (let i = 0; i < turns; i++) {
      m.push({ role: "assistant", content: "a" });
      m.push({ role: "user", content: "u" });
    }
    return m;
  };
  assert(doorRequest(thread(0), 1) > 0);
  // Past round 1's messages: refused at round 1, sent at round 2.
  const long = thread(FEAST_TURN_CAP + 1);
  assertEquals(
    (() => {
      try {
        doorRequest(long, 1);
        return "sent";
      } catch (e) {
        return (e as Error).message;
      }
    })(),
    "the door would refuse this turn: this feast's conversation is too long",
  );
  assert(doorRequest(long, 2) > 0);
  let refused = "";
  try {
    doorRequest(thread(0), FEAST_MAX_ROUNDS + 1);
  } catch (e) {
    refused = (e as Error).message;
  }
  assert(refused.includes("round"), refused);
  assert(MAX_COLLATE_BYTES > 0);
});

Deno.test("loop — the spend guard stops it before the next call", async () => {
  let spent = 0;
  const f = fakes(
    [turn(use("check_plan")), turn(use("check_plan"))],
    {},
    { over: () => spent > 1 },
  );
  const collate = f.deps.collate;
  f.deps.collate = (m, round) => {
    spent += 1.5;
    return collate(m, round);
  };
  const { outcome } = await collationLoop("{meal}", f.deps);
  assertEquals(outcome, "spend_cap");
  assertEquals(f.sent.length, 1);
});

Deno.test("loop — a refusal, or a question the script cannot answer, ends the run", async () => {
  const refusal = fakes([{
    content: [],
    stop_reason: "refusal",
    usage: USAGE,
  }]);
  const r = await collationLoop("{meal}", refusal.deps);
  assertEquals(r.outcome, "refusal");
  assertEquals(r.messages.length, 1);

  const person = fakes([turn(use("ask_cook"))], {
    ask_cook: { pending: true },
  });
  assertEquals(
    (await collationLoop("{meal}", person.deps)).outcome,
    "needs_person",
  );
});
