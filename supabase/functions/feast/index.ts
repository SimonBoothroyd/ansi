// Edge function: feast, the feast planner's relay.
//
//   breakdown: one recipe → one model call → its tasks
//   collate:   the conversation so far, and its round → one model call → the
//              agent's next blocks
//
// The app holds the conversation and runs every tool: `ask_cook` is its
// question sheet, `check_plan` and `submit_plan` its Dart checker. This door
// adds the prompt and the tools, spends the model call, and hands the blocks
// back, as `ask` does. It shares Ask's caller gate, household key and failure
// shapes.
//
// **It reads and writes nothing.** No database seam at all
// (`no_write.test.ts`); the breakdown cache is the app's.
//
// **It streams.** An Opus turn that thinks and then writes a whole plan takes
// minutes, so the answer is `text/event-stream`: a `heartbeat` while the model
// works, then one `result` or `error`.

import type {
  FeastAdapter,
  FeastBreakdownReply,
  FeastMessage,
  FeastReply,
} from "../_shared/feast_types.ts";
import { ImportError } from "../_shared/errors.ts";
import {
  type Failure,
  failureBody,
  failureFor as sharedFailureFor,
} from "../_shared/failures.ts";
import {
  HEARTBEAT_INTERVAL_MS,
  jsonResponse,
  SSE_HEADERS,
  sseFrame,
} from "../_shared/http_edge.ts";

export { ImportError };

/** The injected collaborators. The real adapter is wired in `live.ts`. */
export interface FeastDeps {
  adapter: FeastAdapter;
  /** How often a `heartbeat` goes out while the model works. A test seam. */
  heartbeatMs?: number;
}

/** One recipe to break down: the recipe as the app sends it, with its dish
 *  id and the work its tasks must cover. */
export interface BreakdownRequest {
  mode: "breakdown";
  recipe: Record<string, unknown> & { dish: string };
  requiredSources: string[];
}

/** One turn of the collation: the whole conversation, ending on the app,
 *  and the round it is in. */
export interface CollateRequest {
  mode: "collate";
  messages: FeastMessage[];
  /** From 1. Each *Keep planning* sends the same conversation with the next
   *  round, and each round buys another {@link FEAST_TURN_CAP} turns. */
  round: number;
}

export type FeastRequest = BreakdownRequest | CollateRequest;

// --- Caps --------------------------------------------------------------------

/**
 * The most turns the agent may take in one round, chosen with the pin: the
 * paid runs took six or seven (four questions, a check, a submit), so 15
 * leaves room for more questions and a few failed checks. At the round's cap
 * the door makes no model call and answers `turn_cap`, so the app shows *Not
 * quite there*: its best plan with what still clashes, and *Keep planning*,
 * which sends the same conversation with the next round.
 */
export const FEAST_TURN_CAP = 15;

/**
 * The most rounds one conversation may have: ten *Keep planning*s' worth, 150
 * turns. Every round is spent on the household's own key, and a plan that has
 * not passed in ten rounds will not pass in eleven; past it the request is
 * malformed (400). *Start over* is a fresh conversation at round 1.
 */
export const FEAST_MAX_ROUNDS = 10;

/** The turns a conversation may have taken by the end of [round]. */
export function turnCapFor(round: number, cap = FEAST_TURN_CAP): number {
  return round * cap;
}

/**
 * The most messages a collation may carry in one round: the first turn, then
 * a question or a tool round per agent turn, up to the cap.
 */
export const MAX_MESSAGES = 2 * FEAST_TURN_CAP + 1;

/**
 * The most messages a collation may carry by [round]: {@link MAX_MESSAGES}
 * a round. A conversation that has used up its round's turns (2 × 15 × round
 * + 1 messages) passes the count, so it is told `turn_cap`, not that it is
 * malformed.
 */
export function maxMessagesFor(round: number): number {
  return round * MAX_MESSAGES;
}

/**
 * The most bytes a collation may weigh in one round, as JSON. The first
 * turn's breakdowns are about 18 KB and each plan about 12 KB, sent in
 * `check_plan` and again in `submit_plan`; the rest is thinking signatures,
 * which carry the reasoning sealed and grow with it, at up to tens of KB a
 * turn. Two MB holds a round's turns with room.
 */
export const MAX_COLLATE_BYTES = 2 * 1024 * 1024;

/**
 * The most bytes a collation may weigh by [round]: the size cap scales with
 * the turns, {@link MAX_COLLATE_BYTES} a round, so 20 MB at the last round,
 * inside the Messages API's 32 MB request limit. The model's context window
 * (1M tokens) may bind first; the API's refusal then comes back as an error.
 */
export function maxCollateBytesFor(round: number): number {
  return round * MAX_COLLATE_BYTES;
}

/** The most bytes one recipe may weigh, as JSON. A big recipe is ~20 KB. */
export const MAX_BREAKDOWN_BYTES = 256 * 1024;

// --- The app's wait ----------------------------------------------------------
//
// The app's feast client (slice 5) mirrors these by hand; the ordering against
// the door's own budgets and the platform's limits is asserted in
// `_shared/timeouts.test.ts`.

/** The silence after which the app gives up on a feast call: several missed
 *  heartbeats, and well inside the platform's idle timeout. */
export const FEAST_APP_SILENCE_MS = 45_000;

/** The app's whole wait for one feast call: past the longest turn's budget,
 *  so the door gives up first, with a sentence. */
export const FEAST_APP_TOTAL_MS = 360_000;

/** The block types each side may send. */
const USER_BLOCKS = new Set(["text", "tool_result"]);
const ASSISTANT_BLOCKS = new Set([
  "text",
  "tool_use",
  "thinking",
  "redacted_thinking",
]);

/** The agent's turns so far: every assistant message. */
export function assistantTurns(messages: FeastMessage[]): number {
  return messages.filter((m) => m.role === "assistant").length;
}

/** What the app is told at a round's cap: no model call was made. */
export interface TurnCapFailure {
  status: 422;
  error: string;
  code: "turn_cap";
  /** The round that ran out. *Keep planning* sends `round + 1`, up to
   *  {@link FEAST_MAX_ROUNDS}. */
  round: number;
}

/** The `turn_cap` failure when [request] has used up its round, else null. */
export function turnCapReached(request: CollateRequest): TurnCapFailure | null {
  if (assistantTurns(request.messages) < turnCapFor(request.round)) {
    return null;
  }
  return {
    status: 422,
    error: "The planner has used this round without a plan that passes. " +
      "Here is its best plan, with what still clashes.",
    code: "turn_cap",
    round: request.round,
  };
}

/** Runs one request. Pure orchestration over the injected `deps`. */
export function feast(
  req: FeastRequest,
  deps: FeastDeps,
): Promise<FeastBreakdownReply | FeastReply> {
  if (req.mode === "breakdown") {
    const { required_sources: _, ...recipe } = req.recipe;
    return deps.adapter.breakdown(recipe, req.requiredSources);
  }
  return deps.adapter.collate(req.messages);
}

// --- HTTP boundary -----------------------------------------------------------

/** Why one message is unusable, or null when it is fine. */
function messageError(m: unknown, i: number): string | null {
  if (!m || typeof m !== "object" || Array.isArray(m)) {
    return `message ${i} must be an object`;
  }
  const msg = m as Record<string, unknown>;
  const expected = i % 2 === 0 ? "user" : "assistant";
  if (msg.role !== expected) {
    return `message ${i} must be from the ${expected}: turns alternate, ` +
      "starting with the app";
  }
  const content = msg.content;
  if (typeof content === "string") {
    return content.trim() === "" ? `message ${i} is empty` : null;
  }
  if (!Array.isArray(content) || content.length === 0) {
    return `message ${i} must carry text or blocks`;
  }
  const allowed = expected === "user" ? USER_BLOCKS : ASSISTANT_BLOCKS;
  for (const block of content) {
    const type = block && typeof block === "object"
      ? (block as Record<string, unknown>).type
      : undefined;
    if (typeof type !== "string" || !allowed.has(type)) {
      return `message ${i} carries a block the ${expected} cannot send`;
    }
  }
  return null;
}

const bytesOf = (v: unknown) =>
  new TextEncoder().encode(JSON.stringify(v)).length;

function parseBreakdown(
  body: Record<string, unknown>,
): { request: FeastRequest } | { error: string } {
  const recipe = body.recipe;
  if (!recipe || typeof recipe !== "object" || Array.isArray(recipe)) {
    return { error: "a breakdown needs `recipe`" };
  }
  const r = recipe as Record<string, unknown>;
  if (typeof r.dish !== "string" || r.dish.trim() === "") {
    return { error: "`recipe.dish` must name the dish" };
  }
  const sources = r.required_sources;
  if (
    !Array.isArray(sources) || !sources.every((s) => typeof s === "string")
  ) {
    return { error: "`recipe.required_sources` must be a list of refs" };
  }
  if (bytesOf(recipe) > MAX_BREAKDOWN_BYTES) {
    return { error: "this recipe is too long to break down" };
  }
  return {
    request: {
      mode: "breakdown",
      recipe: r as BreakdownRequest["recipe"],
      requiredSources: sources as string[],
    },
  };
}

function parseCollate(
  body: Record<string, unknown>,
): { request: FeastRequest } | { error: string } {
  const round = body.round ?? 1; // missing or null: the first round
  if (
    typeof round !== "number" || !Number.isInteger(round) || round < 1 ||
    round > FEAST_MAX_ROUNDS
  ) {
    return {
      error: `\`round\` must be a whole number from 1 to ${FEAST_MAX_ROUNDS}`,
    };
  }
  const messages = body.messages;
  if (!Array.isArray(messages) || messages.length === 0) {
    return { error: "a collation needs `messages`" };
  }
  if (
    messages.length > maxMessagesFor(round) ||
    bytesOf(messages) > maxCollateBytesFor(round)
  ) {
    return { error: "this feast's conversation is too long" };
  }
  for (let i = 0; i < messages.length; i++) {
    const error = messageError(messages[i], i);
    if (error) return { error };
  }
  if (messages.length % 2 === 0) {
    return { error: "the conversation must end on the app's turn" };
  }
  return {
    request: { mode: "collate", messages: messages as FeastMessage[], round },
  };
}

/**
 * Parses a decoded JSON body into a {@link FeastRequest}, or an error message
 * (⇒ 400). Total: it never throws, because it runs before the handler's
 * try/catch. Blocks pass through untouched past their `type` — a thinking
 * block is only valid as it was produced.
 */
export function parseRequestBody(
  body: unknown,
): { request: FeastRequest } | { error: string } {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return { error: "body must be a JSON object" };
  }
  const b = body as Record<string, unknown>;
  if (b.mode === "breakdown") return parseBreakdown(b);
  if (b.mode === "collate") return parseCollate(b);
  return { error: "`mode` must be breakdown or collate" };
}

/**
 * What the app is told when a call throws. The shapes are
 * `_shared/failures.ts`'s, shared with every model door.
 */
export function failureFor(e: unknown): Failure {
  const failure = sharedFailureFor(e, { fn: "feast", subject: "feast" });
  // The shared 500 names an import; this door is not one.
  return failure.status === 500 && !failure.code
    ? { status: 500, error: "the feast could not be planned — try again" }
    : failure;
}

// --- The answer is a stream --------------------------------------------------
//
// Anything known before the model call (method, malformed body, the turn cap)
// is a plain JSON status. Past that the status is committed as 200, and the
// outcome arrives as the last event:
//
//   `heartbeat` `{elapsed_ms}`               — at once, then every interval
//                                              while the model works
//   `result`    `{content, stop_reason, usage}` (collate) or
//               `{breakdown, stop_reason, usage}` (breakdown) — last, on
//               success
//   `error`     `{error, code?}`             — last, instead, on failure;
//                                              `code` names a household-key
//                                              failure
//
// The heartbeat is the door's own clock, not the model's output: Opus thinks
// in silence, so a working turn can send nothing for minutes. A stream that
// goes quiet past the app's silence rung means the door itself died.

function streamFeast(
  request: FeastRequest,
  deps: FeastDeps,
  startedAt: number,
): Response {
  const encoder = new TextEncoder();
  const every = deps.heartbeatMs ?? HEARTBEAT_INTERVAL_MS;
  let beat: ReturnType<typeof setInterval> | undefined;
  let open = true;
  const body = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send = (event: string, data: unknown) => {
        if (!open) return;
        try {
          controller.enqueue(encoder.encode(sseFrame(event, data)));
        } catch {
          open = false; // the app hung up; the turn finishes unheard
        }
      };
      const heartbeat = () =>
        send("heartbeat", { elapsed_ms: Date.now() - startedAt });
      heartbeat();
      beat = setInterval(heartbeat, every);
      try {
        send("result", await feast(request, deps));
      } catch (e) {
        send("error", failureBody(failureFor(e)));
      } finally {
        clearInterval(beat);
        if (open) {
          open = false;
          controller.close();
        }
      }
    },
    cancel() {
      open = false;
      clearInterval(beat);
    },
  });
  return new Response(body, { status: 200, headers: SSE_HEADERS });
}

/** Builds the HTTP handler over injected `deps`. */
export function makeHandler(
  deps: FeastDeps,
): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    const startedAt = Date.now();
    if (req.method !== "POST") {
      return jsonResponse(405, { error: "POST required" });
    }
    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return jsonResponse(400, { error: "invalid JSON body" });
    }
    const parsed = parseRequestBody(body);
    if ("error" in parsed) return jsonResponse(400, { error: parsed.error });
    const request = parsed.request;
    const capped = request.mode === "collate" ? turnCapReached(request) : null;
    if (capped) {
      // No model call: the app keeps its best plan, shows what clashes, and
      // offers Keep planning (the next round) or Start over.
      const { status, ...body } = capped;
      return jsonResponse(status, body);
    }
    return streamFeast(request, deps, startedAt);
  };
}

// Production wiring lives in `live.ts`, loaded only when this module is the
// served entry point, so the orchestration and its tests never pull in an
// adapter that wants an API key.
if (import.meta.main) {
  // Not a top-level await: `live.ts` imports back from this module, so awaiting
  // here would deadlock module evaluation.
  import("./live.ts").then((m) => m.serveFeast());
}
