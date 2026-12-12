// Who is calling: the caller as the verified token names them. Shared by
// every door that spends a model call, and by `set-claude-key`.
//
// This module has zero imports, so testing auth does not pull in a `live.ts`
// module graph (the Postgres driver, a provider adapter).
//
// It reads the `household_id` claim the `add_household_claim` hook stamps into
// the caller's JWT. The Supabase gateway verifies the signature first
// (`verify_jwt = true`); this file only decodes verified claims. It
// authorises, it never authenticates. Who pays is the household's own Claude
// key (`claude_door.ts`), not an allowlist.

export interface Caller {
  userId: string;
  householdId: string;
}

export interface AuthFailure {
  error: string;
  status: number;
}

/** base64url JSON segment → object (UTF-8 safe; tolerates missing padding). */
function decodeSegment(seg: string): Record<string, unknown> | null {
  try {
    const b64 = seg.replace(/-/g, "+").replace(/_/g, "/").padEnd(
      Math.ceil(seg.length / 4) * 4,
      "=",
    );
    const bin = atob(b64);
    const bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0));
    const parsed = JSON.parse(new TextDecoder().decode(bytes));
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return null;
    }
    return parsed as Record<string, unknown>;
  } catch {
    return null;
  }
}

/**
 * Reads the caller from the request's bearer token.
 *
 * 401 — no bearer token, or a token that is not three decodable segments.
 * 403 — a valid token with no `household_id` claim (not onboarded).
 */
export function readCaller(req: Request): Caller | AuthFailure {
  const header = req.headers.get("Authorization") ?? "";
  const token = header.startsWith("Bearer ") ? header.slice(7).trim() : "";
  if (!token) return { error: "missing bearer token", status: 401 };
  const parts = token.split(".");
  const claims = parts.length === 3 ? decodeSegment(parts[1]) : null;
  if (!claims) return { error: "malformed bearer token", status: 401 };
  const householdId = typeof claims.household_id === "string"
    ? claims.household_id
    : "";
  if (!householdId) {
    return {
      error: "no household on this account — finish onboarding first",
      status: 403,
    };
  }
  return { userId: String(claims.sub ?? ""), householdId };
}
