// The five Claude doors on a household's own key, each run as its `live.ts`
// runs it: the caller gate, `openClaudeDoor` over a fake key store, the door's
// own handler, and — for every failure — the REAL Claude adapter over a fake
// `fetch`, so the `x-api-key` header, the error path and the log lines are the
// production ones. Success goes through a fake client.
//
// Every case also checks the runtime half of the no-secret rule: neither the
// household's key, its sealed value, the KEK nor the caller's token appears
// in a log line or a response body. (`no_secret_logs.test.ts` is the source
// half.)

import { assert, assertEquals } from "@std/assert";
import { readCaller } from "./auth.ts";
import { isClosed, openClaudeDoor } from "./claude_door.ts";
import { last4, sealKey } from "./claude_key.ts";
import {
  bearerFor,
  FakeDoors,
  fakeWiring,
  FAMILY,
  HOME,
  kek,
  kekSecret,
} from "./claude_key_fake.ts";
import { KEY_FAILURES } from "./failures.ts";
import { jsonResponse } from "./http_edge.ts";
import { ClaudeHaikuAdapter } from "./adapters/claude.ts";
import { ClaudeReceiptAdapter } from "./adapters/claude_receipt.ts";
import { ClaudeLabelAdapter } from "./adapters/claude_label.ts";
import { ClaudeAskAdapter } from "./adapters/claude_ask.ts";
import { ClaudeFeastAdapter } from "./adapters/claude_feast.ts";
import { makeHandler as recipeHandler } from "../import-recipe/index.ts";
import { makeHandler as receiptHandler } from "../import-receipt/index.ts";
import { makeHandler as labelHandler } from "../read-label/index.ts";
import { makeHandler as askHandler } from "../ask/index.ts";
import { makeHandler as feastHandler } from "../feast/index.ts";
import type { ExtractionResult, RawLineItem } from "./types.ts";

const KEY = "sk-ant-api03-SENTINEL-household-key-0000000000-z9z9";
const KEK_SECRET = kekSecret("k1", 1);
const TOKEN = bearerFor(HOME);

// A JPEG header whose frame is already small, so `resizeForUpload` passes the
// bytes through without decoding (and without loading imagescript).
const TINY_JPEG = btoa(String.fromCharCode(
  ...[0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08, 0x00, 0x10, 0x00, 0x10],
  ...new Array(16).fill(0),
));

// --- Success fakes, one per door ---------------------------------------------

function extraction(): ExtractionResult {
  const line: RawLineItem = {
    qty: 200,
    qty_low: null,
    qty_high: null,
    unit: "g",
    unit_mappable: true,
    ingredient_text: "rice",
    notes: null,
    raw_amount: "200 g",
    optional: false,
    confidence: 0.9,
  };
  return {
    title: "Rice",
    servings_base: 2,
    servings_raw: "Serves 2",
    yield_raw: null,
    total_time_seconds: null,
    cook_time_seconds: null,
    keeps_for_days: null,
    freezable: null,
    freezer_days: null,
    truncated: false,
    image_quality: "ok",
    parse_warnings: [],
    groups: [{ name: null, line_items: [line] }],
    steps: [],
  } as unknown as ExtractionResult;
}

// --- The five doors ----------------------------------------------------------

interface Door {
  fn: string;
  body: unknown;
  live(apiKey: string): object;
  fake(): object;
  // deno-lint-ignore no-explicit-any
  handler(adapter: any): (req: Request) => Promise<Response>;
}

const noMatches = (lines: RawLineItem[]) =>
  Promise.resolve(
    lines.map((raw) => ({ raw, band: "none" as const, candidates: [] })),
  );

const DOORS: Door[] = [
  {
    fn: "import-recipe",
    body: { images: [TINY_JPEG] },
    live: (apiKey) => new ClaudeHaikuAdapter({ apiKey }),
    fake: () => ({
      name: "fake",
      transcribe: () =>
        Promise.resolve({
          source: "transcription",
          url: null,
          jsonld: null,
          text: "Rice. 200 g rice.",
        }),
      sanitize: () => Promise.resolve(extraction()),
    }),
    handler: (adapter) =>
      recipeHandler({
        adapter,
        matchLines: noMatches,
        fetchBlob: () => Promise.reject(new Error("no page in this test")),
      }),
  },
  {
    fn: "import-receipt",
    body: { images: [TINY_JPEG] },
    live: (apiKey) => new ClaudeReceiptAdapter({ apiKey }),
    fake: () => ({
      name: "fake",
      transcribe: () => Promise.resolve(["SHOP\nRICE 1.99\nTOTAL 1.99"]),
      structure: () =>
        Promise.resolve({
          store_printed: "SHOP",
          purchased_at_printed: null,
          subtotal_printed: null,
          tax_printed: null,
          total_printed: "1.99",
          lines: [{
            printed_text: "RICE 1.99",
            name_printed: "RICE",
            amount_printed: "1.99",
            count: 1,
            each_printed: null,
            discount_printed: null,
            kind: "item",
            weight: null,
            low_confidence: false,
          }],
          notes: [],
        }),
    }),
    handler: (adapter) =>
      receiptHandler({
        adapter,
        matchLines: noMatches,
        recallMatches: () => Promise.resolve(new Map()),
      }),
  },
  {
    fn: "read-label",
    body: { images: [TINY_JPEG] },
    live: (apiKey) => new ClaudeLabelAdapter({ apiKey }),
    fake: () => ({
      name: "fake",
      read: () =>
        Promise.resolve({
          serving: null,
          per_serving: null,
          per_100: null,
          notes: [],
        }),
    }),
    handler: (adapter) => labelHandler({ adapter }),
  },
  {
    fn: "ask",
    body: { messages: [{ role: "user", content: "what's for tea?" }] },
    live: (apiKey) => new ClaudeAskAdapter({ apiKey }),
    fake: () => ({
      model: "fake",
      turn: () =>
        Promise.resolve({
          content: [{ type: "text", text: "Rice." }],
          stop_reason: "end_turn",
        }),
    }),
    handler: (adapter) => askHandler({ adapter }),
  },
  {
    fn: "feast",
    body: { mode: "collate", messages: [{ role: "user", content: "{}" }] },
    live: (apiKey) => new ClaudeFeastAdapter({ apiKey, baseBackoffMs: 1 }),
    fake: () => ({
      model: "fake",
      effort: "high",
      collate: () =>
        Promise.resolve({
          content: [{ type: "text", text: "Planned." }],
          stop_reason: "end_turn",
          usage: {
            input_tokens: 1,
            output_tokens: 1,
            cache_read_tokens: 0,
            cache_write_tokens: 0,
          },
        }),
    }),
    handler: (adapter) => feastHandler({ adapter }),
  },
];

// --- Running one door as live.ts does ------------------------------------------

interface Outcome {
  status: number;
  /** The JSON body, or the SSE stream's last `result`/`error` frame. */
  event: "json" | "result" | "error";
  data: Record<string, unknown>;
  /** Everything said to the console, and every byte of the body. */
  logs: string;
  raw: string;
  /** The `x-api-key` each call to Anthropic carried. */
  sentKeys: string[];
}

/** Anthropic, as a fake: every call answers `status` with `body`. */
function anthropicAnswering(status: number, body: unknown, sent: string[]) {
  return (_url: string | URL | Request, init?: RequestInit) => {
    sent.push(new Headers(init?.headers).get("x-api-key") ?? "");
    return Promise.resolve(
      new Response(JSON.stringify(body), {
        status,
        headers: { "content-type": "application/json" },
      }),
    );
  };
}

async function run(
  door: Door,
  doors: FakeDoors,
  client: "live" | "fake",
  anthropic?: { status: number; body: unknown },
): Promise<Outcome> {
  const keks = { current: await kek("k1", 1), previous: null };
  const said: string[] = [];
  const sentKeys: string[] = [];
  const saved = {
    error: console.error,
    log: console.log,
    warn: console.warn,
    info: console.info,
    debug: console.debug,
    fetch: globalThis.fetch,
  };
  const capture = (...a: unknown[]) =>
    said.push(
      a.map((x) => x instanceof Error ? `${x.message}\n${x.stack}` : String(x))
        .join(" "),
    );
  console.error =
    console.log =
    console.warn =
    console.info =
    console.debug =
      capture;
  if (anthropic) {
    globalThis.fetch = anthropicAnswering(
      anthropic.status,
      anthropic.body,
      sentKeys,
    ) as typeof fetch;
  }
  try {
    const req = new Request("https://fn.test", {
      method: "POST",
      headers: { Authorization: TOKEN, "content-type": "application/json" },
      body: JSON.stringify(door.body),
    });
    const caller = readCaller(req);
    assert(!("error" in caller));
    const opened = await openClaudeDoor(
      req,
      caller,
      fakeWiring(doors, keks),
      door.fn,
    );
    const res = isClosed(opened)
      ? jsonResponse(opened.status, opened.body)
      : await door.handler(
        opened.watch(
          client === "live" ? door.live(opened.apiKey) : door.fake(),
        ),
      )(req);
    const raw = await res.text();
    let event: Outcome["event"] = "json";
    let data: Record<string, unknown> = {};
    if ((res.headers.get("content-type") ?? "").includes("event-stream")) {
      for (const frame of raw.split("\n\n")) {
        const ev = frame.match(/^event: (\w+)/m)?.[1];
        const d = frame.match(/^data: (.*)$/m)?.[1];
        if ((ev === "result" || ev === "error") && d) {
          event = ev;
          data = JSON.parse(d);
        }
      }
    } else {
      data = JSON.parse(raw);
    }
    return {
      status: res.status,
      event,
      data,
      logs: said.join("\n"),
      raw,
      sentKeys,
    };
  } finally {
    console.error = saved.error;
    console.log = saved.log;
    console.warn = saved.warn;
    console.info = saved.info;
    console.debug = saved.debug;
    globalThis.fetch = saved.fetch;
  }
}

async function withKey(): Promise<{ doors: FakeDoors; sealed: string }> {
  const doors = new FakeDoors();
  const sealed = await sealKey(KEY, FAMILY, await kek("k1", 1));
  await doors.store(FAMILY, sealed, "k1", last4(KEY));
  return { doors, sealed };
}

/** No key, no sealed value, no KEK and no caller token, anywhere. */
function assertNoSecret(o: Outcome, sealed?: string) {
  const secrets = [
    KEY,
    KEK_SECRET.slice(3),
    TOKEN.slice("Bearer ".length),
    ...(sealed ? [sealed, sealed.slice(3)] : []),
  ];
  for (const s of secrets) {
    assert(!o.logs.includes(s), `a log line carries a secret:\n${o.logs}`);
    assert(!o.raw.includes(s), `the body carries a secret:\n${o.raw}`);
  }
}

/** The code, wherever this door puts a failure. */
function codeOf(o: Outcome): unknown {
  return o.data.code;
}

const anthropicError = (type: string, message: string) => ({
  type: "error",
  error: { type, message },
});

for (const door of DOORS) {
  Deno.test(`${door.fn} — no key: no_key, and Anthropic is never called`, async () => {
    const doors = new FakeDoors();
    const o = await run(door, doors, "live", { status: 200, body: {} });
    assertEquals(o.status, KEY_FAILURES.no_key.status);
    assertEquals(codeOf(o), "no_key");
    assertEquals(o.data.error, KEY_FAILURES.no_key.error);
    assertEquals(o.sentKeys, []);
    assertNoSecret(o);
  });

  Deno.test(`${door.fn} — refused: key_refused, and the key is marked refused`, async () => {
    const { doors, sealed } = await withKey();
    const o = await run(door, doors, "live", {
      status: 401,
      body: anthropicError("authentication_error", "invalid x-api-key"),
    });
    assertEquals(codeOf(o), "key_refused");
    assertEquals(o.data.error, KEY_FAILURES.key_refused.error);
    if (o.event === "json") assertEquals(o.status, 403);
    assertEquals(doors.row().state, "refused");
    // The household's own key went to Anthropic, and only there.
    assert(o.sentKeys.length > 0 && o.sentKeys.every((k) => k === KEY));
    assertNoSecret(o, sealed);
  });

  Deno.test(`${door.fn} — out of credit: no_credit, marked, and a good call clears it`, async () => {
    const { doors, sealed } = await withKey();
    const o = await run(door, doors, "live", {
      status: 400,
      body: anthropicError(
        "invalid_request_error",
        "Your credit balance is too low to access the Anthropic API.",
      ),
    });
    assertEquals(codeOf(o), "no_credit");
    if (o.event === "json") assertEquals(o.status, 402);
    assertEquals(doors.row().state, "no_credit");
    assertNoSecret(o, sealed);

    const later = await run(door, doors, "fake");
    assertEquals(later.status, 200);
    assert(later.event !== "error", JSON.stringify(later.data));
    assertEquals(doors.row().state, "set");
  });

  Deno.test(`${door.fn} — busy: busy, and the state is unchanged`, async () => {
    const { doors, sealed } = await withKey();
    const o = await run(door, doors, "live", {
      status: 529,
      body: anthropicError("overloaded_error", "Overloaded"),
    });
    assertEquals(codeOf(o), "busy");
    if (o.event === "json") assertEquals(o.status, 503);
    assertEquals(doors.row().state, "set");
    assertEquals(doors.calls.filter((c) => c.startsWith("mark")), []);
    assertNoSecret(o, sealed);
  });

  Deno.test(`${door.fn} — success through a fake client`, async () => {
    const { doors, sealed } = await withKey();
    const o = await run(door, doors, "fake");
    assertEquals(o.status, 200);
    assert(
      o.event === "json" ? !("error" in o.data) : o.event === "result",
      JSON.stringify(o.data),
    );
    assertNoSecret(o, sealed);
  });

  Deno.test(`${door.fn} — an answer that echoes the key reaches no log and no body`, async () => {
    // Anthropic does not echo a key; a proxy or a future error body might.
    // The 400 is not a key failure, so it takes the logged 500 path.
    const { doors, sealed } = await withKey();
    const o = await run(door, doors, "live", {
      status: 400,
      body: anthropicError("invalid_request_error", `bad request for ${KEY}`),
    });
    assertEquals(codeOf(o), undefined);
    assert(o.logs.includes("[redacted]"), o.logs);
    assertNoSecret(o, sealed);
  });
}
