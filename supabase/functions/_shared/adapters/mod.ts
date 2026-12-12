// Adapter registry + re-exports. The eval harness swaps adapters by name; the
// edge function wires the chosen one. Constructing an adapter needs no key.

export {
  decodeMockSanitize,
  fixedMock,
  MOCK_MODEL,
  MockAdapter,
  mockUsage,
} from "./mock.ts";
export type { MockAdapterOptions } from "./mock.ts";
export {
  CLAUDE_HAIKU_MODEL,
  CLAUDE_IMPORT_MODEL,
  CLAUDE_IMPORT_THINKING,
  CLAUDE_OPUS_MODEL,
  CLAUDE_SONNET_MODEL,
  ClaudeHaikuAdapter,
  decodeClaudeSanitize,
  decodeClaudeTranscribe,
} from "./claude.ts";
export {
  decodeGeminiSanitize,
  decodeGeminiTranscribe,
  GEMINI_FLASH_MODEL,
  GEMINI_FLASH_MODEL_PREVIOUS,
  GeminiFlashAdapter,
} from "./gemini.ts";
export {
  decodeGptSanitize,
  decodeGptTranscribe,
  GPT_MINI_MODEL,
  GPT_MINI_MODEL_PREVIOUS,
  GptMiniAdapter,
} from "./gpt.ts";
export {
  anthropicUsage,
  emptyUsage,
  geminiUsage,
  openAiUsage,
} from "./usage.ts";
export {
  coerceExtractionResult,
  EXTRACTION_JSON_SCHEMA,
  ExtractionParseError,
  flattenLines,
  structuralIssues,
  validateExtractionResult,
} from "./schema.ts";
export { MissingKeyError, ProviderHttpError } from "./http.ts";
import { requireKey } from "./http.ts";

import type { ExtractAdapter, ExtractionResult } from "../types.ts";
import {
  CLAUDE_HAIKU_MODEL,
  CLAUDE_IMPORT_MODEL,
  CLAUDE_OPUS_MODEL,
  CLAUDE_SONNET_MODEL,
  ClaudeHaikuAdapter,
} from "./claude.ts";
import { GEMINI_FLASH_MODEL, GeminiFlashAdapter } from "./gemini.ts";
import { GPT_MINI_MODEL, GptMiniAdapter } from "./gpt.ts";
import { decodeClaudeSanitize } from "./claude.ts";
import { decodeGeminiSanitize } from "./gemini.ts";
import { decodeGptSanitize } from "./gpt.ts";

/** The provider adapters the eval harness benchmarks. */
export type ProviderName =
  | "claude-haiku"
  | "claude-haiku-5-5"
  | "claude-haiku-4-5"
  | "claude-haiku-5-5-low"
  | "claude-sonnet"
  | "claude-sonnet-low"
  | "claude-opus"
  | "claude-opus-low"
  | "gemini-flash"
  | "gpt-5-mini";

export const PROVIDER_NAMES: ProviderName[] = [
  "claude-haiku",
  "claude-haiku-5-5",
  "claude-haiku-4-5",
  "claude-haiku-5-5-low",
  "claude-sonnet",
  "claude-sonnet-low",
  "claude-opus",
  "claude-opus-low",
  "gemini-flash",
  "gpt-5-mini",
];

/**
 * HTTP budgets for the adaptive-thinking benchmark lanes. Thinking streams as
 * empty blocks, so a Sonnet/Opus call is legitimately silent for minutes and
 * the production defaults would abort it. Production stays on the defaults.
 */
const BENCH_BUDGETS = { idleTimeoutMs: 240_000, deadlineMs: 600_000 };

/**
 * Builds a live provider adapter by name. Throws `MissingKeyError` when the
 * provider's key env var is unset; keyless callers fall back to the mock.
 */
export function buildProvider(name: ProviderName): ExtractAdapter {
  // The eval runners' own key. No function reads it: a door calls Claude only
  // with the household's key (`_shared/claude_door.ts`), and
  // `_shared/no_operator_key.test.ts` holds that.
  const apiKey = () => requireKey("ANTHROPIC_API_KEY", "Claude");
  switch (name) {
    case "claude-haiku":
      return new ClaudeHaikuAdapter({ apiKey: apiKey() });
    case "claude-haiku-5-5":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_IMPORT_MODEL,
        name,
      });
    case "claude-haiku-4-5":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_HAIKU_MODEL,
        name,
      });
    case "claude-haiku-5-5-low":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_IMPORT_MODEL,
        name,
        effort: "low",
        ...BENCH_BUDGETS,
      });
    case "claude-sonnet":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_SONNET_MODEL,
        name,
        ...BENCH_BUDGETS,
      });
    case "claude-sonnet-low":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_SONNET_MODEL,
        name,
        effort: "low",
        ...BENCH_BUDGETS,
      });
    case "claude-opus":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_OPUS_MODEL,
        name,
        ...BENCH_BUDGETS,
      });
    case "claude-opus-low":
      return new ClaudeHaikuAdapter({
        apiKey: apiKey(),
        model: CLAUDE_OPUS_MODEL,
        name,
        effort: "low",
        ...BENCH_BUDGETS,
      });
    case "gemini-flash":
      return new GeminiFlashAdapter();
    case "gpt-5-mini":
      return new GptMiniAdapter();
  }
}

/** The pinned model id each provider name sends. */
export const PROVIDER_MODELS: Record<ProviderName, string> = {
  "claude-haiku": CLAUDE_IMPORT_MODEL,
  "claude-haiku-5-5": CLAUDE_IMPORT_MODEL,
  "claude-haiku-4-5": CLAUDE_HAIKU_MODEL,
  "claude-haiku-5-5-low": CLAUDE_IMPORT_MODEL,
  "claude-sonnet": CLAUDE_SONNET_MODEL,
  "claude-sonnet-low": CLAUDE_SONNET_MODEL,
  "claude-opus": CLAUDE_OPUS_MODEL,
  "claude-opus-low": CLAUDE_OPUS_MODEL,
  "gemini-flash": GEMINI_FLASH_MODEL,
  "gpt-5-mini": GPT_MINI_MODEL,
};

/**
 * Verbatim provider response → `ExtractionResult`, by provider name, so a
 * persisted paid run can be re-scored through the decode the live call used.
 */
export const RESPONSE_DECODERS: Record<
  ProviderName,
  (raw: unknown) => ExtractionResult
> = {
  "claude-haiku": decodeClaudeSanitize,
  "claude-haiku-5-5": decodeClaudeSanitize,
  "claude-haiku-4-5": decodeClaudeSanitize,
  "claude-haiku-5-5-low": decodeClaudeSanitize,
  "claude-sonnet": decodeClaudeSanitize,
  "claude-sonnet-low": decodeClaudeSanitize,
  "claude-opus": decodeClaudeSanitize,
  "claude-opus-low": decodeClaudeSanitize,
  "gemini-flash": decodeGeminiSanitize,
  "gpt-5-mini": decodeGptSanitize,
};
