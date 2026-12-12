// The production binding of the key's database half: migration 0063's four
// service-role doors, called over the project's REST API, and the one read
// that says which household the caller is in.
//
// It goes through PostgREST rather than a Postgres connection so that the two
// doors with no database seam (`read-label`, `ask`) can read their household's
// key without gaining one: nothing here can name a table to write. The
// platform injects `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` and
// `SUPABASE_ANON_KEY` into every function; none is set by hand.
//
// What leaves this module in an error is a door's name and an HTTP status.
// Never an argument: one of them is a sealed key.

import type { KeyDoors, KeyState, StoredKey } from "./claude_key.ts";

export interface RestOptions {
  url?: string;
  serviceKey?: string;
  anonKey?: string;
  /** Fetch seam: the global `fetch` in production, a stub in tests. */
  fetchImpl?: typeof fetch;
}

/** A key door that did not answer 2xx. Carries the door and the status. */
export class KeyDoorError extends Error {
  constructor(readonly door: string, readonly status: number) {
    super(`key door ${door} answered HTTP ${status}`);
    this.name = "KeyDoorError";
  }
}

function required(name: string, value: string | undefined): string {
  const v = (value ?? "").trim();
  if (v === "") throw new Error(`${name} is not set`);
  return v;
}

function base(opts: RestOptions): string {
  return required("SUPABASE_URL", opts.url ?? Deno.env.get("SUPABASE_URL"))
    .replace(/\/+$/, "");
}

/** The four doors, as the service role. */
export function restKeyDoors(opts: RestOptions = {}): KeyDoors {
  const fetchImpl = opts.fetchImpl ?? fetch;
  const rpc = async (door: string, args: Record<string, unknown>) => {
    const key = required(
      "SUPABASE_SERVICE_ROLE_KEY",
      opts.serviceKey ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
    );
    const res = await fetchImpl(`${base(opts)}/rest/v1/rpc/${door}`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        apikey: key,
        Authorization: `Bearer ${key}`,
      },
      body: JSON.stringify(args),
    });
    if (!res.ok) {
      await res.body?.cancel();
      throw new KeyDoorError(door, res.status);
    }
    const text = await res.text();
    return text === "" ? null : JSON.parse(text);
  };

  return {
    async sealed(familyId: string): Promise<StoredKey | null> {
      const rows = await rpc("claude_key_sealed", { p_family: familyId });
      const row = Array.isArray(rows) ? rows[0] : null;
      if (!row) return null;
      return {
        sealed: typeof row.sealed === "string" ? row.sealed : null,
        kekId: typeof row.kek_id === "string" ? row.kek_id : null,
        state: (row.state ?? "none") as KeyState,
        last4: typeof row.last4 === "string" ? row.last4 : null,
      };
    },
    async store(familyId, sealed, kekId, last4) {
      await rpc("claude_key_store", {
        p_family: familyId,
        p_sealed: sealed,
        p_kek_id: kekId,
        p_last4: last4,
      });
    },
    async mark(familyId, state) {
      await rpc("claude_key_mark", { p_family: familyId, p_state: state });
    },
    async clear(familyId) {
      await rpc("claude_key_clear", { p_family: familyId });
    },
  };
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * The household (family id) of the home the caller's token names, read AS
 * THE CALLER: their own bearer token against the household table, whose RLS
 * (0063) shows a home only to a live member of its household. So a token
 * whose claim names a home the person is no longer in finds nothing, and the
 * signature is checked again by PostgREST. `null` means "not your household".
 */
export function restFamilyOf(
  opts: RestOptions = {},
): (req: Request, homeId: string) => Promise<string | null> {
  const fetchImpl = opts.fetchImpl ?? fetch;
  return async (req: Request, homeId: string): Promise<string | null> => {
    if (!UUID.test(homeId)) return null;
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth.startsWith("Bearer ")) return null;
    const anon = required(
      "SUPABASE_ANON_KEY",
      opts.anonKey ?? Deno.env.get("SUPABASE_ANON_KEY"),
    );
    const res = await fetchImpl(
      `${base(opts)}/rest/v1/household?select=cookbook_id&id=eq.${homeId}`,
      { headers: { apikey: anon, Authorization: auth } },
    );
    if (res.status === 401 || res.status === 403) {
      await res.body?.cancel();
      return null;
    }
    if (!res.ok) {
      await res.body?.cancel();
      throw new KeyDoorError("household", res.status);
    }
    const rows = await res.json();
    const family = Array.isArray(rows) ? rows[0]?.cookbook_id : null;
    return typeof family === "string" ? family : null;
  };
}
