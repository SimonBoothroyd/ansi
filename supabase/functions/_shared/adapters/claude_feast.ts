// The feast adapter: the breakdown (one recipe → its tasks, a structured
// output) and one turn of the collation (the feast's tools declared, nothing
// executed here). The app runs every tool.
//
// Its own model pin and effort, chosen by the feast eval (`evals/runner/
// FEAST.md`, the paid check `run_feast_live.ts`), not the import doors' or
// Ask's. Claude Opus 5.5 cannot turn thinking off, takes no sampling
// parameters and no prefill, and answers forced `tool_choice` with a 400: the
// request sends adaptive thinking, an effort, `tool_choice: auto`, and the
// conversation exactly as the app sent it.
//
// Streamed from Anthropic: an Opus turn that thinks and then writes a whole
// plan can take minutes. The stream assembler keeps every block verbatim —
// `thinking` with its signature, `tool_use` with its input rebuilt from the
// `input_json_delta`s, text — because a thinking block is valid only as it was
// produced, and the app replays it.
//
// The key is always the caller's: a household's own, opened by
// `_shared/claude_door.ts`, or an eval runner's. No environment default.

import type {
  Breakdown,
  FeastAdapter,
  FeastBlock,
  FeastBreakdownReply,
  FeastMessage,
  FeastReply,
  FeastUsage,
} from "../feast_types.ts";
import { ImportError } from "../errors.ts";
import type { ProviderCallSink } from "../types.ts";
import {
  breakdownUserTurn,
  FEAST_BREAKDOWN_PROMPT,
  FEAST_BREAKDOWN_SCHEMA,
  FEAST_COLLATE_PROMPT,
  FEAST_TOOLS,
} from "../prompts/feast.ts";
import { schemaProblems } from "../json_schema_lite.ts";
import { ProviderHttpError, type StreamAssembler, streamJson } from "./http.ts";
import { anthropicUsage, emitCall } from "./usage.ts";

/**
 * The feast door's pin. The complete id: no alias, no date suffix.
 * Provisional: the subscription runs favour it, and the paid check
 * (`evals/runner/run_feast_live.ts`) is what confirms or replaces it.
 */
export const CLAUDE_FEAST_MODEL = "claude-opus-5-5";

/** The levels `output_config.effort` takes. */
export type FeastEffort = "low" | "medium" | "high" | "xhigh" | "max";
export const FEAST_EFFORTS: readonly FeastEffort[] = [
  "low",
  "medium",
  "high",
  "xhigh",
  "max",
];

/**
 * The feast's effort. Provisional, like the pin. Set on every request:
 * Opus 5.5's default is `medium`, and the runs were judged at `high`.
 */
export const CLAUDE_FEAST_EFFORT: FeastEffort = "high";

const ANTHROPIC_URL = "https://api.anthropic.com/v1/messages";
const ANTHROPIC_VERSION = "2023-06-01";

/**
 * Ceilings, not targets: a reached one cuts a breakdown or a plan off
 * mid-object, which fails the turn. Room for adaptive thinking at high effort
 * plus the visible answer (a breakdown is a few thousand tokens, a plan in a
 * tool call about four thousand). Streaming is what makes ceilings this high
 * safe. The paid check records each call's output, so they can be lowered.
 */
export const FEAST_BREAKDOWN_MAX_TOKENS = 32_000;
export const FEAST_COLLATE_MAX_TOKENS = 64_000;

// --- The model rung of the feast's timeout ladder ----------------------------
//
// Thinking is not shown (Opus 5.5's default display), so while the model
// thinks the stream from Anthropic can carry nothing for minutes: silence on
// this leg is not a fault, and the idle timer is set to the whole budget. The
// door's own heartbeat (`feast/index.ts`) is what keeps the gateway and the
// app from reading a thinking turn as a dead one. The ladder's arithmetic is
// `_shared/timeouts.test.ts`.

/** One recipe's breakdown: retries included. */
export const FEAST_BREAKDOWN_DEADLINE_MS = 240_000;

/** One collation turn, the longest: it may think, then write the whole plan. */
export const FEAST_COLLATE_DEADLINE_MS = 300_000;

/** The block types a collation turn may carry back to the app. */
const KEPT_BLOCKS = new Set([
  "thinking",
  "redacted_thinking",
  "text",
  "tool_use",
]);

function obj(v: unknown): Record<string, unknown> | null {
  return typeof v === "object" && v !== null && !Array.isArray(v)
    ? v as Record<string, unknown>
    : null;
}

/**
 * Folds an Anthropic message stream back into the object the non-streaming
 * endpoint returns, every block verbatim:
 *
 *   `text`       its `text_delta`s joined (and any `citations_delta`s kept)
 *   `thinking`   its `thinking_delta`s and `signature_delta`s joined
 *   `redacted_thinking` as it started: its `data` comes whole
 *   `tool_use`   its `input` parsed from the joined `input_json_delta`s at the
 *                block's stop; input that does not parse is left `null`, for
 *                the decoder to refuse
 *
 * Nothing is added to a block that the API did not send, so a block replays
 * exactly. `message_start` carries the shell and the input half of `usage`,
 * `message_delta` the stop reason and the output half. An `error` frame is the
 * provider failing; no `message_stop` is a stream that died mid-answer.
 */
export function feastAssembler(provider: string): StreamAssembler {
  const blocks: Record<string, unknown>[] = [];
  /** A tool call's input as it arrives, by block index. */
  const json = new Map<number, string>();
  let shell: Record<string, unknown> = {};
  let stopped = false;
  return {
    push(event: string, data: unknown): boolean {
      const d = obj(data) ?? {};
      switch (event) {
        case "message_start": {
          shell = { ...(obj(d.message) ?? {}) };
          return false;
        }
        case "content_block_start": {
          const index = typeof d.index === "number" ? d.index : blocks.length;
          const start = obj(d.content_block) ?? { type: "text", text: "" };
          blocks[index] = { ...start };
          if (start.type === "tool_use") json.set(index, "");
          return false;
        }
        case "content_block_delta": {
          const index = typeof d.index === "number" ? d.index : 0;
          const delta = obj(d.delta) ?? {};
          const block = blocks[index] ??= { type: "text", text: "" };
          const add = (field: string, piece: unknown) => {
            if (typeof piece !== "string") return;
            const was = block[field];
            block[field] = (typeof was === "string" ? was : "") + piece;
          };
          switch (delta.type) {
            case "text_delta":
              add("text", delta.text);
              break;
            case "thinking_delta":
              add("thinking", delta.thinking);
              break;
            case "signature_delta":
              add("signature", delta.signature);
              break;
            case "input_json_delta":
              if (typeof delta.partial_json === "string") {
                json.set(index, (json.get(index) ?? "") + delta.partial_json);
              }
              break;
            case "citations_delta": {
              const was = Array.isArray(block.citations) ? block.citations : [];
              block.citations = [...was, delta.citation];
              break;
            }
          }
          // True for every delta: the provider is generating.
          return true;
        }
        case "content_block_stop": {
          const index = typeof d.index === "number" ? d.index : 0;
          const text = json.get(index);
          if (text !== undefined && blocks[index]) {
            json.delete(index);
            // No deltas at all is a call with no arguments: keep the start's.
            if (text.trim() !== "") {
              try {
                blocks[index].input = JSON.parse(text);
              } catch {
                blocks[index].input = null;
              }
            }
          }
          return false;
        }
        case "message_delta": {
          shell = { ...shell, ...(obj(d.delta) ?? {}) };
          const usage = obj(d.usage);
          // Merged, not replaced: `message_start` holds the input and cache
          // counts, `message_delta` the final output count.
          if (usage) shell.usage = { ...(obj(shell.usage) ?? {}), ...usage };
          return false;
        }
        case "message_stop":
          stopped = true;
          return false;
        case "error":
          // The provider gave up mid-answer (`overloaded_error`, usually).
          throw new ProviderHttpError(provider, 503, JSON.stringify(data));
        default:
          return false; // `ping`, and anything a later API version adds
      }
    },
    finish(): unknown | null {
      if (!stopped) return null;
      return { ...shell, content: blocks.filter((b) => b !== undefined) };
    },
  };
}

/** What the call was billed, from the assembled response. */
export function feastUsage(res: unknown): FeastUsage {
  const u = anthropicUsage(res);
  return {
    input_tokens: u?.input_tokens ?? null,
    output_tokens: u?.output_tokens ?? null,
    cache_read_tokens: u?.cache_read_tokens ?? null,
    cache_write_tokens: u?.cache_write_tokens ?? null,
  };
}

function stopOf(res: unknown): string {
  const stop = obj(res)?.stop_reason;
  return typeof stop === "string" ? stop : "end_turn";
}

function contentOf(res: unknown): FeastBlock[] {
  const content = obj(res)?.content;
  return (Array.isArray(content) ? content : []).filter((b): b is FeastBlock =>
    obj(b) !== null && typeof (b as FeastBlock).type === "string"
  );
}

/** The assembled response → one collation turn, replayable. */
export function decodeFeastTurn(res: unknown): FeastReply {
  const stop = stopOf(res);
  const usage = feastUsage(res);
  if (stop === "refusal") {
    // As at Ask: the app drops the turn rather than keep half of one.
    return { content: [], stop_reason: "refusal", usage };
  }
  if (stop === "max_tokens") {
    // A plan cut off mid-call cannot be run or replayed.
    throw new ImportError(
      "the plan ran past the longest answer one turn may give — try again",
    );
  }
  const content = contentOf(res).filter((b) => KEPT_BLOCKS.has(b.type));
  if (content.some((b) => b.type === "tool_use" && obj(b.input) === null)) {
    throw new ImportError(
      "a step of the plan came back unreadable — try again",
    );
  }
  if (!content.some((b) => b.type === "text" || b.type === "tool_use")) {
    throw new ImportError("the planner did not finish its turn — try again");
  }
  return { content, stop_reason: stop, usage };
}

/**
 * The assembled response → one recipe's breakdown, checked against
 * {@link FEAST_BREAKDOWN_SCHEMA} and, when given, the recipe's dish.
 */
export function decodeFeastBreakdown(
  res: unknown,
  dish?: string,
): FeastBreakdownReply {
  const stop = stopOf(res);
  const usage = feastUsage(res);
  if (stop === "refusal") return { breakdown: null, stop_reason: stop, usage };
  if (stop === "max_tokens") {
    throw new ImportError(
      "this recipe is too long to break down in one go",
    );
  }
  const text = contentOf(res).find((b) =>
    b.type === "text" && typeof b.text === "string"
  )?.text as string | undefined;
  let value: unknown;
  try {
    value = JSON.parse(text ?? "");
  } catch {
    throw new ImportError("the breakdown came back unreadable — try again");
  }
  const problems = schemaProblems(FEAST_BREAKDOWN_SCHEMA, value);
  const got = obj(value)?.dish;
  if (dish !== undefined && got !== dish) {
    problems.push(`$.dish: ${JSON.stringify(got)}, not ${dish}`);
  }
  if (problems.length > 0) {
    // The paths only: what the model wrote is the household's recipe.
    console.error(
      `feast: breakdown off its schema: ${
        problems.map((p) => p.split(":")[0]).slice(0, 5).join(", ")
      }`,
    );
    throw new ImportError("the breakdown came back unreadable — try again");
  }
  return { breakdown: value as Breakdown, stop_reason: stop, usage };
}

export interface ClaudeFeastAdapterOptions {
  /** The key to call with: a household's own (`claude_door.ts`), or an eval's. */
  apiKey: string;
  model?: string; // defaults to CLAUDE_FEAST_MODEL
  effort?: FeastEffort; // defaults to CLAUDE_FEAST_EFFORT
  breakdownMaxTokens?: number;
  collateMaxTokens?: number;
  /** Fetch seam for tests. */
  fetchImpl?: typeof fetch;
  /** Backoff base; a test seam so retry paths don't cost seconds. */
  baseBackoffMs?: number;
}

export class ClaudeFeastAdapter implements FeastAdapter {
  readonly model: string;
  readonly effort: FeastEffort;
  readonly #apiKey: string;
  readonly #breakdownMaxTokens: number;
  readonly #collateMaxTokens: number;
  readonly #fetchImpl?: typeof fetch;
  readonly #baseBackoffMs?: number;
  /** Optional observer (evals); unset in production. */
  onCall?: ProviderCallSink;

  constructor(opts: ClaudeFeastAdapterOptions) {
    this.model = opts.model ?? CLAUDE_FEAST_MODEL;
    this.effort = opts.effort ?? CLAUDE_FEAST_EFFORT;
    this.#apiKey = opts.apiKey;
    this.#breakdownMaxTokens = opts.breakdownMaxTokens ??
      FEAST_BREAKDOWN_MAX_TOKENS;
    this.#collateMaxTokens = opts.collateMaxTokens ?? FEAST_COLLATE_MAX_TOKENS;
    this.#fetchImpl = opts.fetchImpl;
    this.#baseBackoffMs = opts.baseBackoffMs;
  }

  /** The breakdown's request body. Exposed for the pin and cache tests. */
  breakdownBody(
    recipe: Record<string, unknown>,
    requiredSources: string[],
  ): Record<string, unknown> {
    return {
      model: this.model,
      max_tokens: this.#breakdownMaxTokens,
      thinking: { type: "adaptive" },
      // The prompt never varies, so it is the one breakpoint: the schema
      // rides in `output_config`, and the recipe in the user turn.
      system: [
        {
          type: "text",
          text: FEAST_BREAKDOWN_PROMPT,
          cache_control: { type: "ephemeral" },
        },
      ],
      output_config: {
        effort: this.effort,
        format: { type: "json_schema", schema: FEAST_BREAKDOWN_SCHEMA },
      },
      messages: [
        { role: "user", content: breakdownUserTurn(recipe, requiredSources) },
      ],
    };
  }

  /** One collation turn's request body. Exposed for the pin and cache tests. */
  collateBody(messages: FeastMessage[]): Record<string, unknown> {
    return {
      model: this.model,
      max_tokens: this.#collateMaxTokens,
      thinking: { type: "adaptive" },
      // The tools render before the system block, so this one breakpoint
      // caches both: neither varies between feasts.
      system: [
        {
          type: "text",
          text: FEAST_COLLATE_PROMPT,
          cache_control: { type: "ephemeral" },
        },
      ],
      // Not `eager_input_streaming`: the door hands back whole turns, so
      // nothing reads a call's input early, and with it on the API would no
      // longer hold `ask_cook` to its strict schema.
      tools: FEAST_TOOLS,
      // Forced tool use is a 400 on this model; the prompt says when to call.
      tool_choice: { type: "auto" },
      // The growing thread, by the API's automatic breakpoint: each turn
      // reads the one before back at a tenth of the input price (the
      // breakdowns, the plan the agent last checked) instead of sending it
      // again. A write costs 1.25x, and only on what the last turn added.
      cache_control: { type: "ephemeral" },
      output_config: { effort: this.effort },
      messages,
    };
  }

  async #call(
    op: "breakdown" | "collate",
    body: Record<string, unknown>,
    deadlineMs: number,
  ): Promise<unknown> {
    const startedAt = performance.now();
    const res = await streamJson({
      url: ANTHROPIC_URL,
      headers: {
        "x-api-key": this.#apiKey,
        "anthropic-version": ANTHROPIC_VERSION,
      },
      provider: "Claude",
      body,
      assembler: () => feastAssembler("Claude"),
      deadlineMs,
      // Thinking is silent on the wire: see the ladder above.
      idleTimeoutMs: deadlineMs,
      baseBackoffMs: this.#baseBackoffMs,
      fetchImpl: this.#fetchImpl,
    });
    const usage = feastUsage(res);
    // One line per call, so the spend can be read off the function log.
    console.log(
      `feast: ${op} ${this.model} effort=${this.effort} ` +
        `in=${usage.input_tokens ?? "?"} out=${usage.output_tokens ?? "?"} ` +
        `cache_read=${usage.cache_read_tokens ?? "?"} ` +
        `cache_write=${usage.cache_write_tokens ?? "?"} ` +
        `stop=${stopOf(res)}`,
    );
    emitCall(this.onCall, {
      provider: "claude-feast",
      model: this.model,
      op,
      usage: anthropicUsage(res),
      latency_ms: Math.round(performance.now() - startedAt),
      raw: res,
    });
    return res;
  }

  async breakdown(
    recipe: Record<string, unknown>,
    requiredSources: string[],
  ): Promise<FeastBreakdownReply> {
    const res = await this.#call(
      "breakdown",
      this.breakdownBody(recipe, requiredSources),
      FEAST_BREAKDOWN_DEADLINE_MS,
    );
    const dish = typeof recipe.dish === "string" ? recipe.dish : undefined;
    return decodeFeastBreakdown(res, dish);
  }

  async collate(messages: FeastMessage[]): Promise<FeastReply> {
    const res = await this.#call(
      "collate",
      this.collateBody(messages),
      FEAST_COLLATE_DEADLINE_MS,
    );
    return decodeFeastTurn(res);
  }
}
