// Edge function: set-claude-key — a household sets or removes its own Claude
// key (plan 0068, ADR-0020 §9, the model's §6).
//
//   POST {key: "sk-ant-…"}  → checked with Anthropic's free models list, then
//                             sealed under the current KEK and stored
//   POST {remove: true}     → the key is deleted; the household reads `none`
//
// Both answer `{key: {state, last4}}`, the shape `my_household()` returns, so
// the app can show the new state without a second read. The key is never
// returned, never logged and never synced; it crosses the wire once, in this
// POST body, which platform request logs do not record.
//
// The household is the caller's own: the gateway verifies the JWT, and the
// home it names is read as the caller (`familyOf`), so a token whose claim
// names a home the person has left reaches nothing.

import { readCaller } from "../_shared/auth.ts";
import {
  type Keks,
  type KeyDoors,
  last4,
  sealKey,
} from "../_shared/claude_key.ts";
import { failureBody, keyFailure } from "../_shared/failures.ts";
import { jsonResponse } from "../_shared/http_edge.ts";
import type { KeyCheck } from "./check.ts";

/** The injected collaborators: the REST doors in `live.ts`, fakes in tests. */
export interface SetKeyDeps {
  familyOf(req: Request, homeId: string): Promise<string | null>;
  doors: KeyDoors;
  keks(): Promise<Keks>;
  check(apiKey: string): Promise<KeyCheck>;
}

/** What one request asks for. */
export type SetKeyRequest = { set: string } | { remove: true };

/** Shortest and longest key the door takes. Anthropic's are ~108 characters. */
const MIN_KEY = 20;
const MAX_KEY = 512;

/**
 * Parses a decoded JSON body, or an error message (⇒ 400). The message never
 * repeats what was sent.
 */
export function parseRequestBody(
  body: unknown,
): { request: SetKeyRequest } | { error: string } {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return { error: "body must be a JSON object" };
  }
  const b = body as Record<string, unknown>;
  const hasKey = "key" in b;
  if (hasKey && b.remove !== undefined) {
    return { error: "send either `key` or `remove`, not both" };
  }
  if (b.remove === true) return { request: { remove: true } };
  if (!hasKey) return { error: "body must include `key` or `remove: true`" };
  if (typeof b.key !== "string") return { error: "`key` must be a string" };
  const key = b.key.trim();
  if (key.length < MIN_KEY || key.length > MAX_KEY) {
    return { error: "that doesn't look like an Anthropic API key" };
  }
  // Printable ASCII with no spaces: what a header value may carry.
  if (!/^[\x21-\x7e]+$/.test(key)) {
    return { error: "that doesn't look like an Anthropic API key" };
  }
  return { request: { set: key } };
}

/** The household's key as the app shows it. */
function keyShown(state: string, l4: string | null) {
  return { key: { state, last4: l4 } };
}

/** Builds the HTTP handler over injected `deps`. */
export function makeHandler(
  deps: SetKeyDeps,
): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") {
      return jsonResponse(405, { error: "POST required" });
    }
    const caller = readCaller(req);
    if ("error" in caller) {
      return jsonResponse(caller.status, { error: caller.error });
    }
    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return jsonResponse(400, { error: "invalid JSON body" });
    }
    const parsed = parseRequestBody(body);
    if ("error" in parsed) return jsonResponse(400, { error: parsed.error });

    try {
      const familyId = await deps.familyOf(req, caller.householdId);
      if (!familyId) {
        return jsonResponse(403, {
          error: "this account is not in that household",
        });
      }

      if ("remove" in parsed.request) {
        await deps.doors.clear(familyId);
        return jsonResponse(200, keyShown("none", null));
      }

      const apiKey = parsed.request.set;
      // The KEK first: a server that cannot seal should not spend a check.
      const keks = await deps.keks();
      const verdict = await deps.check(apiKey);
      if (verdict === "refused") {
        return jsonResponse(422, {
          error: "Anthropic didn't accept that key.",
          code: "key_refused",
        });
      }
      if (verdict === "busy") {
        const busy = keyFailure("busy");
        return jsonResponse(busy.status, failureBody(busy));
      }
      const sealed = await sealKey(apiKey, familyId, keks.current);
      await deps.doors.store(familyId, sealed, keks.current.id, last4(apiKey));
      return jsonResponse(200, keyShown("set", last4(apiKey)));
    } catch (e) {
      // A missing KEK, missing REST credentials or a door that did not
      // answer. The name and message are ours and carry no value.
      console.error(
        `set-claude-key: failed: ${
          e instanceof Error ? `${e.name}: ${e.message}` : "unknown failure"
        }`,
      );
      return jsonResponse(500, {
        error: "setting a Claude key is not configured",
      });
    }
  };
}

// Production wiring lives in `live.ts`, loaded only when this module is the
// served entry point, so the handler and its tests never read a secret.
if (import.meta.main) {
  // Not a top-level await: `live.ts` imports back from this module.
  import("./live.ts").then((m) => m.serveSetClaudeKey());
}
