// The feast door's boundary: what a request must look like, the caps, the
// rounds and their turn cap (no model call), and the streamed answer —
// heartbeats while the model works, then one `result` or `error`. The adapter
// is a fake.

import { assert, assertEquals } from "@std/assert";
import type {
  FeastAdapter,
  FeastBreakdownReply,
  FeastMessage,
  FeastReply,
} from "../_shared/feast_types.ts";
import { ImportError } from "../_shared/errors.ts";
import { ProviderHttpError } from "../_shared/adapters/http.ts";
import { collectSse } from "../import-recipe/sse_test_helper.ts";
import {
  assistantTurns,
  failureFor,
  FEAST_MAX_ROUNDS,
  FEAST_TURN_CAP,
  makeHandler,
  MAX_BREAKDOWN_BYTES,
  MAX_COLLATE_BYTES,
  MAX_MESSAGES,
  maxCollateBytesFor,
  maxMessagesFor,
  parseRequestBody,
  turnCapFor,
} from "./index.ts";

const USAGE = {
  input_tokens: 10,
  output_tokens: 20,
  cache_read_tokens: 0,
  cache_write_tokens: 5,
};

const TURN: FeastReply = {
  content: [
    { type: "thinking", thinking: "", signature: "sig" },
    {
      type: "tool_use",
      id: "toolu_1",
      name: "ask_cook",
      input: { topic: "oven", question: "Roasties first?", options: [] },
    },
  ],
  stop_reason: "tool_use",
  usage: USAGE,
};

const BROKEN_DOWN: FeastBreakdownReply = {
  breakdown: { dish: "gravy", tasks: [] },
  stop_reason: "end_turn",
  usage: USAGE,
};

/** A fake adapter that records what it was asked, answering after `delayMs`. */
function fake(
  opts: { delayMs?: number; fail?: unknown } = {},
): FeastAdapter & { calls: unknown[][] } {
  const calls: unknown[][] = [];
  const after = <T>(value: T): Promise<T> =>
    new Promise((resolve, reject) =>
      setTimeout(
        () => (opts.fail ? reject(opts.fail) : resolve(value)),
        opts.delayMs ?? 0,
      )
    );
  return {
    model: "fake",
    effort: "high",
    calls,
    breakdown(recipe, sources) {
      calls.push(["breakdown", recipe, sources]);
      return after(BROKEN_DOWN);
    },
    collate(messages) {
      calls.push(["collate", messages]);
      return after(TURN);
    },
  };
}

function post(body: unknown): Request {
  return new Request("https://fn.test/feast", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

/** A conversation with `turns` agent turns, ending on the app. */
function conversation(turns: number): FeastMessage[] {
  const out: FeastMessage[] = [{ role: "user", content: '{"meal": 1}' }];
  for (let i = 0; i < turns; i++) {
    out.push({ role: "assistant", content: TURN.content });
    out.push({
      role: "user",
      content: [{
        type: "tool_result",
        tool_use_id: "toolu_1",
        content: '{"answer":"One oven"}',
      }],
    });
  }
  return out;
}

const RECIPE = {
  dish: "gravy",
  title: "Easy Vegan Gravy",
  groups: [],
  required_sources: ["step:gravy.1"],
};

// --- Parsing -----------------------------------------------------------------

Deno.test("parse — a breakdown needs a recipe with its dish and its work", () => {
  const ok = parseRequestBody({ mode: "breakdown", recipe: RECIPE });
  assert("request" in ok);
  assertEquals(ok.request.mode, "breakdown");
  for (
    const bad of [
      { mode: "breakdown" },
      { mode: "breakdown", recipe: [] },
      { mode: "breakdown", recipe: { ...RECIPE, dish: "" } },
      { mode: "breakdown", recipe: { ...RECIPE, required_sources: "x" } },
      { mode: "breakdown", recipe: { ...RECIPE, required_sources: [1] } },
      { mode: "bake", recipe: RECIPE },
      null,
      [],
    ]
  ) {
    assert("error" in parseRequestBody(bad), JSON.stringify(bad));
  }
});

Deno.test("parse — a collation alternates from the app and ends on it", () => {
  assert(
    "request" in parseRequestBody({
      mode: "collate",
      messages: conversation(2),
    }),
  );
  const bad: unknown[] = [
    [],
    conversation(1).slice(0, 2), // ends on the agent
    [{ role: "assistant", content: "hi" }],
    [{ role: "user", content: " " }],
    [{ role: "user", content: [{ type: "image" }] }],
    [
      { role: "user", content: "x" },
      { role: "assistant", content: [{ type: "tool_result" }] },
      { role: "user", content: "y" },
    ],
  ];
  for (const messages of bad) {
    assert(
      "error" in parseRequestBody({ mode: "collate", messages }),
      JSON.stringify(messages),
    );
  }
});

Deno.test("parse — round defaults to 1 and is a whole number from 1 to the bound", () => {
  const parsed = parseRequestBody({
    mode: "collate",
    messages: conversation(1),
  });
  assert("request" in parsed && parsed.request.mode === "collate");
  assertEquals(parsed.request.round, 1);
  for (const round of [1, 2, FEAST_MAX_ROUNDS]) {
    const ok = parseRequestBody({
      mode: "collate",
      messages: conversation(1),
      round,
    });
    assert("request" in ok && ok.request.mode === "collate", String(round));
    assertEquals(ok.request.round, round);
  }
  for (
    const round of [0, -1, 1.5, "2", FEAST_MAX_ROUNDS + 1, true, [2]]
  ) {
    const bad = parseRequestBody({
      mode: "collate",
      messages: conversation(1),
      round,
    });
    assert("error" in bad, JSON.stringify(round));
    assert(bad.error.includes("round"), bad.error);
  }
  assertEquals(FEAST_MAX_ROUNDS, 10);
});

Deno.test("handler — a round past the bound is a 400, before any call", async () => {
  const adapter = fake();
  const res = await makeHandler({ adapter })(
    post({
      mode: "collate",
      messages: conversation(1),
      round: FEAST_MAX_ROUNDS + 1,
    }),
  );
  assertEquals(res.status, 400);
  assert((await res.json()).error.includes("round"));
  assertEquals(adapter.calls, []);
});

Deno.test("parse — blocks pass through verbatim, signatures and all", () => {
  const messages = conversation(1);
  const parsed = parseRequestBody({ mode: "collate", messages });
  assert("request" in parsed && parsed.request.mode === "collate");
  assertEquals(parsed.request.messages, messages);
});

Deno.test("caps — the message cap holds exactly the turn cap's worth", () => {
  assertEquals(MAX_MESSAGES, 2 * FEAST_TURN_CAP + 1);
  assert(
    "request" in parseRequestBody({
      mode: "collate",
      messages: conversation(FEAST_TURN_CAP),
    }),
  );
  assert(
    "error" in parseRequestBody({
      mode: "collate",
      messages: conversation(FEAST_TURN_CAP + 1),
    }),
  );
});

Deno.test("caps — each round scales the turns, the messages and the bytes", () => {
  for (let round = 1; round <= FEAST_MAX_ROUNDS; round++) {
    assertEquals(turnCapFor(round), round * FEAST_TURN_CAP);
    assertEquals(maxMessagesFor(round), round * 31);
    assertEquals(maxCollateBytesFor(round), round * MAX_COLLATE_BYTES);
    // A round's whole turns still parse, so the cap answers turn_cap.
    const used = conversation(turnCapFor(round));
    assert(used.length <= maxMessagesFor(round));
    assert(
      "request" in parseRequestBody({ mode: "collate", messages: used, round }),
      `round ${round}`,
    );
  }
  // Past round 1's messages is malformed at round 1, fine at round 2.
  const long = conversation(FEAST_TURN_CAP + 1);
  assert("error" in parseRequestBody({ mode: "collate", messages: long }));
  assert(
    "request" in
      parseRequestBody({ mode: "collate", messages: long, round: 2 }),
  );
  // The last round's bytes stay inside the Messages API's 32 MB request.
  assert(maxCollateBytesFor(FEAST_MAX_ROUNDS) < 32 * 1024 * 1024);
  const heavy = "x".repeat(MAX_COLLATE_BYTES);
  const messages = [{ role: "user", content: heavy }];
  assert("error" in parseRequestBody({ mode: "collate", messages }));
  assert(
    "request" in parseRequestBody({ mode: "collate", messages, round: 2 }),
  );
});

Deno.test("caps — a collation past its bytes, or a recipe past its own, is refused", () => {
  const heavy = "x".repeat(MAX_COLLATE_BYTES);
  assert(
    "error" in parseRequestBody({
      mode: "collate",
      messages: [{ role: "user", content: heavy }],
    }),
  );
  const big = { ...RECIPE, notes: "x".repeat(MAX_BREAKDOWN_BYTES) };
  assert("error" in parseRequestBody({ mode: "breakdown", recipe: big }));
  // The sizes the brief names fit with room: 18 KB of breakdowns, a 12 KB
  // plan sent twice a turn, and a turn's thinking signature, at the cap.
  const turn = 12 * 1024 * 2 + 40 * 1024;
  assert(18 * 1024 + FEAST_TURN_CAP * turn < MAX_COLLATE_BYTES);
});

Deno.test("turn cap — the agent's turns are its assistant messages", () => {
  assertEquals(assistantTurns(conversation(0)), 0);
  assertEquals(assistantTurns(conversation(4)), 4);
});

// --- The handler -------------------------------------------------------------

Deno.test("turn cap — at the cap: no model call, a distinct code, the round", async () => {
  const adapter = fake();
  const res = await makeHandler({ adapter })(
    post({ mode: "collate", messages: conversation(FEAST_TURN_CAP) }),
  );
  assertEquals(res.status, 422);
  const body = await res.json();
  assertEquals(body.code, "turn_cap");
  assertEquals(body.round, 1);
  assert(typeof body.error === "string" && body.error.length > 0);
  // The cook never sees the word.
  assert(!/turns?\b/i.test(body.error), body.error);
  assertEquals(adapter.calls, []);
});

Deno.test("keep planning — the same conversation, the next round, calls again", async () => {
  const adapter = fake();
  const handler = makeHandler({ adapter });
  const used = conversation(FEAST_TURN_CAP);
  const res = await handler(
    post({ mode: "collate", messages: used, round: 2 }),
  );
  assertEquals(res.status, 200);
  const events = await collectSse(res);
  assertEquals(events[events.length - 1].event, "result");
  assertEquals(adapter.calls, [["collate", used]]);
  // Round 2 runs out at twice the cap, and says so.
  const twice = await handler(
    post({
      mode: "collate",
      messages: conversation(turnCapFor(2)),
      round: 2,
    }),
  );
  assertEquals(twice.status, 422);
  const body = await twice.json();
  assertEquals([body.code, body.round], ["turn_cap", 2]);
  assertEquals(adapter.calls.length, 1);
});

Deno.test("keep planning — the last round's cap is the end: the next round is a 400", async () => {
  const adapter = fake();
  const handler = makeHandler({ adapter });
  const last = conversation(turnCapFor(FEAST_MAX_ROUNDS));
  const capped = await handler(
    post({ mode: "collate", messages: last, round: FEAST_MAX_ROUNDS }),
  );
  assertEquals(capped.status, 422);
  assertEquals((await capped.json()).round, FEAST_MAX_ROUNDS);
  const past = await handler(
    post({ mode: "collate", messages: last, round: FEAST_MAX_ROUNDS + 1 }),
  );
  assertEquals(past.status, 400);
  await past.body?.cancel();
  assertEquals(adapter.calls, []);
});

Deno.test("turn cap — one under the cap still calls the model", async () => {
  const adapter = fake();
  const res = await makeHandler({ adapter })(
    post({ mode: "collate", messages: conversation(FEAST_TURN_CAP - 1) }),
  );
  assertEquals(res.status, 200);
  await res.text();
  assertEquals(adapter.calls.length, 1);
});

Deno.test("handler — a bad method or body is a plain status, before any stream", async () => {
  const handler = makeHandler({ adapter: fake() });
  assertEquals(
    (await handler(new Request("https://fn.test", { method: "GET" }))).status,
    405,
  );
  const bad = await handler(
    new Request("https://fn.test", { method: "POST", body: "{" }),
  );
  assertEquals(bad.status, 400);
  const res = await handler(post({ mode: "collate", messages: [] }));
  assertEquals(res.status, 400);
  assertEquals(res.headers.get("content-type"), "application/json");
});

Deno.test("stream — heartbeats while the model works, then the turn as the last event", async () => {
  const adapter = fake({ delayMs: 60 });
  const res = await makeHandler({ adapter, heartbeatMs: 10 })(
    post({ mode: "collate", messages: conversation(1) }),
  );
  assertEquals(res.status, 200);
  assertEquals(res.headers.get("content-type"), "text/event-stream");
  const events = await collectSse(res);
  const last = events[events.length - 1];
  assertEquals(last.event, "result");
  assertEquals(last.data, TURN);
  const beats = events.slice(0, -1);
  // One at once, then on the clock while the fake took its 60 ms.
  assert(beats.length >= 3, `${beats.length} heartbeats`);
  for (const b of beats) {
    assertEquals(b.event, "heartbeat");
    assert(
      typeof (b.data as { elapsed_ms: unknown }).elapsed_ms === "number",
    );
  }
  // The conversation reached the adapter as sent.
  assertEquals(adapter.calls[0][1], conversation(1));
});

Deno.test("stream — a breakdown hands the recipe over without its work list, then the result", async () => {
  const adapter = fake();
  const res = await makeHandler({ adapter })(
    post({ mode: "breakdown", recipe: RECIPE }),
  );
  const events = await collectSse(res);
  assertEquals(events[0].event, "heartbeat");
  assertEquals(events[events.length - 1], {
    event: "result",
    data: BROKEN_DOWN,
  });
  const { required_sources: _, ...recipe } = RECIPE;
  assertEquals(adapter.calls[0], ["breakdown", recipe, ["step:gravy.1"]]);
});

Deno.test("stream — a failure after the status is the last event, with its code", async () => {
  const cases: [unknown, string | undefined][] = [
    [new ImportError("the plan ran out"), undefined],
    [
      new ProviderHttpError(
        "Claude",
        529,
        JSON.stringify({ error: { type: "overloaded_error" } }),
      ),
      "busy",
    ],
    [new ProviderHttpError("Claude", 401, "{}"), "key_refused"],
  ];
  const errors = console.error;
  console.error = () => {};
  try {
    for (const [fail, code] of cases) {
      const res = await makeHandler({ adapter: fake({ fail }) })(
        post({ mode: "collate", messages: conversation(0) }),
      );
      assertEquals(res.status, 200);
      const events = await collectSse(res);
      const last = events[events.length - 1];
      assertEquals(last.event, "error");
      assertEquals((last.data as { code?: string }).code, code);
    }
  } finally {
    console.error = errors;
  }
});

Deno.test("failures — this door's 500 names a feast, not an import", () => {
  const errors = console.error;
  console.error = () => {};
  try {
    const f = failureFor(new Error("boom"));
    assertEquals(f.status, 500);
    assert(!/import/i.test(f.error), f.error);
    const timeout = new Error("slow");
    timeout.name = "ProviderTimeoutError";
    assertEquals(failureFor(timeout).status, 504);
    assertEquals(failureFor(new ImportError("x")).status, 422);
  } finally {
    console.error = errors;
  }
});
