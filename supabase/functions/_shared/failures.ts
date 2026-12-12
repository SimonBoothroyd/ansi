// What a person is told when a model door throws, and the status that would
// carry it had the answer not started streaming. Shared by every Claude door;
// only the subject ("this recipe", "this receipt") differs. The detail goes to
// the function log.

import { ImportError, isTimeoutFailure } from "./errors.ts";
import { ProviderHttpError } from "./adapters/http.ts";

export interface FailureVoice {
  /** The function's own name, for the log line ("import-recipe"). */
  fn: string;
  /** What the person was importing: "recipe" or "receipt". */
  subject: string;
}

/**
 * The household-key failures, by the `code` the app reads (plan 0068's fixed
 * contract). The sentence is for a phone that does not know the code yet;
 * no_key, no_credit and busy say exactly what the app says for that code.
 *
 *   no_key          the household has set no Claude key
 *   key_unreadable  no KEK opens the stored key: paste it again
 *   key_refused     Anthropic answered 401/403 for it
 *   no_credit       Anthropic says the account's credit is too low, or that
 *                   it has reached a spend limit (a 429 whose
 *                   `error.details.error_code` names one)
 *   busy            Anthropic answered 429/529 (rate limit, overloaded)
 */
export type KeyFailureCode =
  | "no_key"
  | "key_unreadable"
  | "key_refused"
  | "no_credit"
  | "busy";

export const KEY_FAILURES: Record<
  KeyFailureCode,
  { status: number; error: string }
> = {
  no_key: {
    status: 403,
    error: "Your household has no Claude key yet. Set one up in Account.",
  },
  key_unreadable: {
    status: 403,
    error: "Ansi can no longer read your household's Claude key. " +
      "Paste it again in Account.",
  },
  key_refused: {
    status: 403,
    error: "Your household's Claude key was refused. " +
      "Set a new one in Account.",
  },
  no_credit: {
    status: 402,
    error: "Your household’s Claude key is out of credit. " +
      "Add credit in the Anthropic console.",
  },
  busy: {
    status: 503,
    error: "Claude is busy, or your Ansi workspace has reached its " +
      "monthly limit. Try again in a minute, or check the limit in the " +
      "Anthropic console.",
  },
};

/** One failure as a person sees it: the status, the words, maybe a code. */
export interface Failure {
  status: number;
  error: string;
  code?: KeyFailureCode;
}

/** The JSON body (or SSE `error` frame) a failure is sent as. */
export function failureBody(f: Failure): { error: string; code?: string } {
  return f.code ? { error: f.error, code: f.code } : { error: f.error };
}

/** A household-key failure, ready to send. */
export function keyFailure(code: KeyFailureCode): Failure {
  return { ...KEY_FAILURES[code], code };
}

/** An Anthropic error body's `error.type` and `error.details.error_code`. */
function anthropicError(
  body: string,
): { type: string | null; code: string | null } {
  try {
    const parsed = JSON.parse(body) as Record<string, unknown>;
    const inner = parsed?.error as Record<string, unknown> | undefined;
    const type = inner?.type ?? parsed?.type;
    const details = inner?.details as Record<string, unknown> | undefined;
    const code = details?.error_code;
    return {
      type: typeof type === "string" ? type : null,
      code: typeof code === "string" ? code : null,
    };
  } catch {
    return { type: null, code: null };
  }
}

/**
 * The `error.details.error_code`s that say the account may spend no more: a
 * 429 `rate_limit_error` carrying one is a spend cap, not a rate limit, and
 * retrying does not help until the owner acts in the console. Anthropic lists
 * the codes under `ErrorDetails`; an unknown code falls back to the type.
 */
const SPEND_LIMIT_CODES = new Set([
  "enforced_spend_limit_reached", // the usage tier's monthly spend cap
  "contract_spend_limit_reached", // the contract's spend limit
]);

/**
 * What Anthropic's answer says about the household's key, or null when it
 * says nothing about it. Read off the status, the error's `type` and its
 * `details.error_code`; the one message read is the long-standing 400 for a
 * credit balance too low, which carries no type of its own.
 */
export function claudeKeyFailure(
  e: unknown,
): "key_refused" | "no_credit" | "busy" | null {
  if (!(e instanceof ProviderHttpError)) return null;
  const { type, code } = anthropicError(e.body);
  if (e.status === 401 || e.status === 403) return "key_refused";
  if (type === "authentication_error" || type === "permission_error") {
    return "key_refused";
  }
  if (e.status === 402 || type === "billing_error") return "no_credit";
  if (e.status === 400 && /credit balance is too low/i.test(e.body)) {
    return "no_credit";
  }
  // Before the 429 rule: a spend cap answers 429 too, and is no rate limit.
  if (code !== null && SPEND_LIMIT_CODES.has(code)) return "no_credit";
  if (e.status === 429 || e.status === 529) return "busy";
  // An overload or rate limit reported inside a stream that had begun.
  if (type === "overloaded_error" || type === "rate_limit_error") return "busy";
  return null;
}

/**
 * The server-side shapes, the same for every door:
 *
 *   the key's  403/402/503 with a `code`: the household's key was refused, is
 *              out of credit, or Claude is busy. The status and words are
 *              {@link KEY_FAILURES}'s.
 *   422: an {@link ImportError}, something the person can act on, in the words
 *        whoever raised it chose.
 *   504: out of time. Says so, and that retrying costs nothing.
 *   500: anything else. The detail can carry provider URLs, prompt fragments
 *        or a connection string, so it is logged and never returned.
 *
 * A stream that went quiet or ended without a result is the reader's to
 * report (`remote_import_repository.dart`).
 */
export function failureFor(e: unknown, voice: FailureVoice): Failure {
  const keyCode = claudeKeyFailure(e);
  if (keyCode) {
    // The status only: Anthropic's body is not the household's business here.
    console.error(
      `${voice.fn}: Claude answered ${(e as ProviderHttpError).status} ` +
        `(${keyCode})`,
    );
    return keyFailure(keyCode);
  }
  if (e instanceof ImportError) return { status: 422, error: e.message };
  if (isTimeoutFailure(e)) {
    console.error(
      `${voice.fn}: extraction timed out: ${
        e instanceof Error ? e.message : String(e)
      }`,
    );
    return {
      status: 504,
      error: `the model took too long to read this ${voice.subject} — ` +
        `nothing has been saved, so it is safe to try again`,
    };
  }
  console.error(
    `${voice.fn}: unhandled failure: ${
      e instanceof Error ? e.stack ?? e.message : String(e)
    }`,
  );
  return { status: 500, error: "import failed" };
}
