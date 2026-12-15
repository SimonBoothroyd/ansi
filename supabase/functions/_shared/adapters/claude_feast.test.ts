// The feast adapter: the pin on the wire, the requests Claude Opus 5.5
// accepts, the stream folded back block by block, and what a response decodes
// to. The provider is a stubbed fetch speaking the Messages API's stream.

import { assert, assertEquals, assertRejects } from "@std/assert";
import type { Breakdown, FeastMessage } from "../feast_types.ts";
import {
  breakdownUserTurn,
  FEAST_BREAKDOWN_PROMPT,
  FEAST_BREAKDOWN_SCHEMA,
  FEAST_COLLATE_PROMPT,
  FEAST_TOOLS,
} from "../prompts/feast.ts";
import { ImportError } from "../errors.ts";
import {
  CLAUDE_FEAST_EFFORT,
  CLAUDE_FEAST_MODEL,
  ClaudeFeastAdapter,
  decodeFeastBreakdown,
  decodeFeastTurn,
  feastAssembler,
} from "./claude_feast.ts";
import { sseFrame, sseResponse } from "./stream_test_helper.ts";

// --- Recorded-shape streams --------------------------------------------------

type Frame = [string, Record<string, unknown>];

const start = (usage: Record<string, number>): Frame => [
  "message_start",
  {
    type: "message_start",
    message: {
      id: "msg_1",
      type: "message",
      role: "assistant",
      model: CLAUDE_FEAST_MODEL,
      content: [],
      stop_reason: null,
      usage,
    },
  },
];
const blockStart = (index: number, block: unknown): Frame => [
  "content_block_start",
  { type: "content_block_start", index, content_block: block },
];
const delta = (index: number, d: unknown): Frame => [
  "content_block_delta",
  { type: "content_block_delta", index, delta: d },
];
const blockStop = (index: number): Frame => [
  "content_block_stop",
  { type: "content_block_stop", index },
];
const end = (stop: string, output: number): Frame[] => [
  [
    "message_delta",
    {
      type: "message_delta",
      delta: { stop_reason: stop, stop_sequence: null },
      usage: { output_tokens: output },
    },
  ],
  ["message_stop", { type: "message_stop" }],
];

const INPUT_USAGE = {
  input_tokens: 120,
  cache_read_input_tokens: 9_000,
  cache_creation_input_tokens: 400,
};

const ASK_INPUT = {
  topic: "oven",
  question: "One oven, two temperatures: which way?",
  options: [
    { label: "All at 200°C", description: "Roasties a little slower." },
    { label: "Yorkshires last", description: "Oven up to 220°C at the end." },
  ],
};

/** A turn that thinks, says a line, then asks the cook: the input split
 *  across deltas mid-string, as the API splits it. */
function toolTurnFrames(): Frame[] {
  const json = JSON.stringify(ASK_INPUT);
  return [
    start(INPUT_USAGE),
    ["ping", { type: "ping" }],
    blockStart(0, { type: "thinking", thinking: "", signature: "" }),
    delta(0, { type: "thinking_delta", thinking: "" }),
    delta(0, { type: "signature_delta", signature: "EqQBCkYIARgC" }),
    delta(0, { type: "signature_delta", signature: "...sealed==" }),
    blockStop(0),
    blockStart(1, { type: "text", text: "" }),
    delta(1, { type: "text_delta", text: "One clash " }),
    delta(1, { type: "text_delta", text: "to settle." }),
    blockStop(1),
    blockStart(2, {
      type: "tool_use",
      id: "toolu_1",
      name: "ask_cook",
      input: {},
    }),
    delta(2, { type: "input_json_delta", partial_json: "" }),
    delta(2, { type: "input_json_delta", partial_json: json.slice(0, 17) }),
    delta(2, { type: "input_json_delta", partial_json: json.slice(17, 60) }),
    delta(2, { type: "input_json_delta", partial_json: json.slice(60) }),
    blockStop(2),
    ...end("tool_use", 3_456),
  ];
}

function fold(frames: Frame[]): unknown {
  const a = feastAssembler("Claude");
  for (const [event, data] of frames) a.push(event, data);
  return a.finish();
}

Deno.test("assembler — thinking keeps its signature, text joins, a tool call's input is rebuilt", () => {
  const res = fold(toolTurnFrames()) as Record<string, unknown>;
  assertEquals(res.content, [
    { type: "thinking", thinking: "", signature: "EqQBCkYIARgC...sealed==" },
    { type: "text", text: "One clash to settle." },
    { type: "tool_use", id: "toolu_1", name: "ask_cook", input: ASK_INPUT },
  ]);
  assertEquals(res.stop_reason, "tool_use");
  // Merged usage: the input half from message_start, the output from
  // message_delta.
  assertEquals(res.usage, { ...INPUT_USAGE, output_tokens: 3_456 });
});

Deno.test("assembler — a thinking summary and a redacted block come back as produced", () => {
  const res = fold([
    start({ input_tokens: 1 }),
    blockStart(0, { type: "thinking", thinking: "", signature: "" }),
    delta(0, { type: "thinking_delta", thinking: "The oven " }),
    delta(0, { type: "thinking_delta", thinking: "clashes." }),
    delta(0, { type: "signature_delta", signature: "sig" }),
    blockStop(0),
    blockStart(1, { type: "redacted_thinking", data: "opaque" }),
    blockStop(1),
    blockStart(2, { type: "text", text: "" }),
    delta(2, { type: "text_delta", text: "Done." }),
    blockStop(2),
    ...end("end_turn", 9),
  ]) as Record<string, unknown>;
  assertEquals(res.content, [
    { type: "thinking", thinking: "The oven clashes.", signature: "sig" },
    { type: "redacted_thinking", data: "opaque" },
    { type: "text", text: "Done." },
  ]);
});

Deno.test("assembler — a call with no arguments keeps its start's input; a cut one is left null", () => {
  const res = fold([
    start({ input_tokens: 1 }),
    blockStart(0, { type: "tool_use", id: "t0", name: "x", input: {} }),
    blockStop(0),
    blockStart(1, { type: "tool_use", id: "t1", name: "y", input: {} }),
    delta(1, { type: "input_json_delta", partial_json: '{"plan": {"tas' }),
    blockStop(1),
    ...end("max_tokens", 64_000),
  ]) as Record<string, unknown>;
  const [a, b] = res.content as Record<string, unknown>[];
  assertEquals(a.input, {});
  assertEquals(b.input, null);
});

Deno.test("assembler — no message_stop is a stream that died, never a partial answer", () => {
  const frames = toolTurnFrames().slice(0, -1);
  assertEquals(fold(frames), null);
});

Deno.test("assembler — an error frame fails the attempt", () => {
  const a = feastAssembler("Claude");
  let threw = false;
  try {
    a.push("error", {
      type: "error",
      error: { type: "overloaded_error", message: "Overloaded" },
    });
  } catch {
    threw = true;
  }
  assert(threw);
});

Deno.test("assembler — a delta says the model is producing; a ping does not", () => {
  const a = feastAssembler("Claude");
  assertEquals(a.push("ping", {}), false);
  a.push(...blockStart(0, { type: "thinking", thinking: "", signature: "" }));
  assertEquals(
    a.push(...delta(0, { type: "signature_delta", signature: "s" })),
    true,
  );
});

// --- Decoding ----------------------------------------------------------------

Deno.test("decode — a tool turn comes back verbatim, with its usage", () => {
  const reply = decodeFeastTurn(fold(toolTurnFrames()));
  assertEquals(reply.stop_reason, "tool_use");
  assertEquals(reply.content.length, 3);
  assertEquals(reply.content[0].signature, "EqQBCkYIARgC...sealed==");
  assertEquals(reply.usage, {
    input_tokens: 120,
    output_tokens: 3_456,
    cache_read_tokens: 9_000,
    cache_write_tokens: 400,
  });
});

Deno.test("decode — a refusal comes back empty, as Ask's does", () => {
  const reply = decodeFeastTurn(fold([
    start({ input_tokens: 5 }),
    blockStart(0, { type: "text", text: "" }),
    delta(0, { type: "text_delta", text: "partial" }),
    blockStop(0),
    ...end("refusal", 2),
  ]));
  assertEquals(reply.content, []);
  assertEquals(reply.stop_reason, "refusal");
  assertEquals(reply.usage.output_tokens, 2);
});

Deno.test("decode — a turn cut off at max_tokens, or an unreadable call, is refused", () => {
  const cut = fold([
    start({ input_tokens: 1 }),
    blockStart(0, { type: "tool_use", id: "t", name: "check_plan", input: {} }),
    delta(0, { type: "input_json_delta", partial_json: '{"plan":' }),
    blockStop(0),
    ...end("max_tokens", 64_000),
  ]);
  let caught: unknown;
  try {
    decodeFeastTurn(cut);
  } catch (e) {
    caught = e;
  }
  assert(caught instanceof ImportError);
  // The same block with an ordinary stop: still not replayable.
  caught = undefined;
  try {
    decodeFeastTurn({ ...(cut as object), stop_reason: "tool_use" });
  } catch (e) {
    caught = e;
  }
  assert(caught instanceof ImportError);
});

Deno.test("decode — thinking alone is not a turn", () => {
  let caught: unknown;
  try {
    decodeFeastTurn({
      content: [{ type: "thinking", thinking: "", signature: "s" }],
      stop_reason: "end_turn",
    });
  } catch (e) {
    caught = e;
  }
  assert(caught instanceof ImportError);
});

/** The smallest breakdown that keeps the schema. */
const BREAKDOWN: Breakdown = {
  dish: "gravy",
  tasks: [{
    id: "gravy-1",
    label: "Finely chop 1 onion",
    kind: "hands",
    minutes_low: 3,
    minutes_high: 5,
    place: "none",
    temp_c: null,
    after: [],
    sources: ["line:abc"],
    holds_minutes: null,
    prep: true,
    timer: null,
  }],
};

const breakdownResponse = (text: string, stop = "end_turn") => ({
  content: [
    { type: "thinking", thinking: "", signature: "s" },
    { type: "text", text },
  ],
  stop_reason: stop,
  usage: { input_tokens: 900, output_tokens: 1_200 },
});

Deno.test("breakdown decode — the structured output, checked against the schema and the dish", () => {
  const reply = decodeFeastBreakdown(
    breakdownResponse(JSON.stringify(BREAKDOWN)),
    "gravy",
  );
  assertEquals(reply.breakdown, BREAKDOWN);
  assertEquals(reply.usage.output_tokens, 1_200);

  for (
    const bad of [
      "not json",
      JSON.stringify({ ...BREAKDOWN, tasks: [{ id: "gravy-1" }] }),
      // A task that cites nothing has lost its link to its recipe.
      JSON.stringify({
        ...BREAKDOWN,
        tasks: [{ ...BREAKDOWN.tasks[0], sources: [] }],
      }),
    ]
  ) {
    let caught: unknown;
    try {
      decodeFeastBreakdown(breakdownResponse(bad), "gravy");
    } catch (e) {
      caught = e;
    }
    assert(caught instanceof ImportError, bad);
  }
  let caught: unknown;
  try {
    decodeFeastBreakdown(
      breakdownResponse(JSON.stringify(BREAKDOWN)),
      "stuffing",
    );
  } catch (e) {
    caught = e;
  }
  assert(caught instanceof ImportError, "another dish's breakdown");
});

Deno.test("breakdown decode — a refusal is a null breakdown; max_tokens is refused", () => {
  const refused = decodeFeastBreakdown(breakdownResponse("", "refusal"));
  assertEquals(refused.breakdown, null);
  assertEquals(refused.stop_reason, "refusal");
  let caught: unknown;
  try {
    decodeFeastBreakdown(breakdownResponse("{", "max_tokens"));
  } catch (e) {
    caught = e;
  }
  assert(caught instanceof ImportError);
});

// --- The requests ------------------------------------------------------------

const MESSAGES: FeastMessage[] = [{ role: "user", content: '{"meal":1}' }];
const RECIPE = { dish: "gravy", title: "Easy Vegan Gravy", groups: [] };

Deno.test("the pin — complete, with no date suffix, at a stated effort", () => {
  assertEquals(CLAUDE_FEAST_MODEL, "claude-opus-5-5");
  assert(!/-\d{8}$/.test(CLAUDE_FEAST_MODEL));
  assertEquals(CLAUDE_FEAST_EFFORT, "high");
  const adapter = new ClaudeFeastAdapter({ apiKey: "k" });
  assertEquals(adapter.model, CLAUDE_FEAST_MODEL);
  assertEquals(adapter.effort, CLAUDE_FEAST_EFFORT);
  const other = new ClaudeFeastAdapter({
    apiKey: "k",
    model: "claude-sonnet-5-5",
    effort: "medium",
  });
  assertEquals(other.collateBody(MESSAGES).model, "claude-sonnet-5-5");
  assertEquals(other.collateBody(MESSAGES).output_config, {
    effort: "medium",
  });
});

/** What Opus 5.5 refuses, absent from both requests. */
function assertAccepted(body: Record<string, unknown>) {
  for (const key of ["temperature", "top_p", "top_k"]) {
    assert(!(key in body), `${key} is a 400 on this model`);
  }
  // Thinking cannot be turned off on this model; adaptive is the only mode.
  assertEquals(body.thinking, { type: "adaptive" });
  // No prefill: the last message is never the assistant's.
  const messages = body.messages as FeastMessage[];
  assertEquals(messages[messages.length - 1].role, "user");
  // One breakpoint on the system block.
  const system = body.system as Record<string, unknown>[];
  assertEquals(system.length, 1);
  assertEquals(system[0].cache_control, { type: "ephemeral" });
}

Deno.test("the collate request — tools, auto choice, effort, and both cache breakpoints", () => {
  const body = new ClaudeFeastAdapter({ apiKey: "k" }).collateBody(MESSAGES);
  assertAccepted(body);
  assertEquals(
    (body.system as { text: string }[])[0].text,
    FEAST_COLLATE_PROMPT,
  );
  assertEquals(body.tools, FEAST_TOOLS);
  // Forced tool use is a 400 on this model.
  assertEquals(body.tool_choice, { type: "auto" });
  assertEquals(body.output_config, { effort: "high" });
  // The growing thread, by the API's automatic breakpoint.
  assertEquals(body.cache_control, { type: "ephemeral" });
  // The conversation goes through exactly as sent.
  assertEquals(body.messages, MESSAGES);
  for (const tool of FEAST_TOOLS) {
    assert(!("eager_input_streaming" in tool), tool.name);
  }
});

Deno.test("the breakdown request — the schema as its output format, the recipe as the user turn", () => {
  const body = new ClaudeFeastAdapter({ apiKey: "k" }).breakdownBody(
    RECIPE,
    ["line:abc"],
  );
  assertAccepted(body);
  assertEquals(
    (body.system as { text: string }[])[0].text,
    FEAST_BREAKDOWN_PROMPT,
  );
  assertEquals(body.output_config, {
    effort: "high",
    format: { type: "json_schema", schema: FEAST_BREAKDOWN_SCHEMA },
  });
  assert(!("tools" in body) && !("tool_choice" in body));
  // One recipe, no thread: nothing to cache past the prompt.
  assert(!("cache_control" in body));
  assertEquals(body.messages, [
    { role: "user", content: breakdownUserTurn(RECIPE, ["line:abc"]) },
  ]);
});

// --- Over the wire -----------------------------------------------------------

function streamed(frames: Frame[], seen: Record<string, unknown>[] = []) {
  return ((_url: string | URL | Request, init?: RequestInit) => {
    seen.push(JSON.parse(String(init?.body)) as Record<string, unknown>);
    return Promise.resolve(
      sseResponse(frames.map(([e, d]) => sseFrame(e, d)), {
        signal: init?.signal,
      }),
    );
  }) as typeof fetch;
}

Deno.test("collate — streamed, logged once with the usage, observed with its op", async () => {
  const seen: Record<string, unknown>[] = [];
  const adapter = new ClaudeFeastAdapter({
    apiKey: "k",
    fetchImpl: streamed(toolTurnFrames(), seen),
  });
  const ops: string[] = [];
  adapter.onCall = (c) => ops.push(`${c.op}:${c.usage?.output_tokens}`);
  const lines: string[] = [];
  const log = console.log;
  console.log = (...a: unknown[]) => lines.push(a.join(" "));
  try {
    const reply = await adapter.collate(MESSAGES);
    assertEquals(reply.content[2].input, ASK_INPUT);
  } finally {
    console.log = log;
  }
  assertEquals(seen[0].stream, true);
  assertEquals(seen[0].model, CLAUDE_FEAST_MODEL);
  assertEquals(ops, ["collate:3456"]);
  assertEquals(lines, [
    "feast: collate claude-opus-5-5 effort=high in=120 out=3456 " +
    "cache_read=9000 cache_write=400 stop=tool_use",
  ]);
});

Deno.test("breakdown — streamed and decoded against the recipe's dish", async () => {
  const text = JSON.stringify(BREAKDOWN);
  const adapter = new ClaudeFeastAdapter({
    apiKey: "k",
    fetchImpl: streamed([
      start({ input_tokens: 800 }),
      blockStart(0, { type: "thinking", thinking: "", signature: "" }),
      delta(0, { type: "signature_delta", signature: "s" }),
      blockStop(0),
      blockStart(1, { type: "text", text: "" }),
      delta(1, { type: "text_delta", text: text.slice(0, 40) }),
      delta(1, { type: "text_delta", text: text.slice(40) }),
      blockStop(1),
      ...end("end_turn", 1_500),
    ]),
  });
  const log = console.log;
  console.log = () => {};
  try {
    const reply = await adapter.breakdown(RECIPE, ["line:abc"]);
    assertEquals(reply.breakdown, BREAKDOWN);
  } finally {
    console.log = log;
  }
});

Deno.test("collate — a provider error surfaces, nothing is invented", async () => {
  const adapter = new ClaudeFeastAdapter({
    apiKey: "k",
    fetchImpl: (() =>
      Promise.resolve(
        new Response("bad request", { status: 400 }),
      )) as typeof fetch,
  });
  await assertRejects(() => adapter.collate(MESSAGES));
});
