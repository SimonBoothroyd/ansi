// Test double for the key's database half: migration 0063's four doors in
// memory, keeping the same rules (store marks `set`; mark touches only a
// stored key and only on a change; clear reads `none`), plus a caller lookup
// that knows one home per household. Used by every key test; never by a
// deployed function.

import type { Kek, Keks, KeyDoors, KeyState, StoredKey } from "./claude_key.ts";
import { parseKek } from "./claude_key.ts";
import type { KeyWiring } from "./claude_door.ts";

export const FAMILY = "aaaaaaaa-1111-4222-8333-444444444444";
export const OTHER_FAMILY = "bbbbbbbb-1111-4222-8333-444444444444";
export const HOME = "cccccccc-1111-4222-8333-444444444444";
export const FOREIGN_HOME = "dddddddd-1111-4222-8333-444444444444";

/** A KEK secret value: `<id>:<base64 of 32 bytes>`. */
export function kekSecret(id: string, fill: number): string {
  return `${id}:${btoa(String.fromCharCode(...new Uint8Array(32).fill(fill)))}`;
}

export async function kek(id: string, fill: number): Promise<Kek> {
  return await parseKek("TEST_KEK", kekSecret(id, fill));
}

interface Row {
  sealed: string | null;
  kekId: string | null;
  state: KeyState;
  last4: string | null;
}

/** The four doors over a map, with every call recorded. */
export class FakeDoors implements KeyDoors {
  readonly rows = new Map<string, Row>();
  readonly calls: string[] = [];
  failStore = false;

  constructor(families: string[] = [FAMILY]) {
    for (const f of families) {
      this.rows.set(f, {
        sealed: null,
        kekId: null,
        state: "none",
        last4: null,
      });
    }
  }

  row(family = FAMILY): Row {
    const r = this.rows.get(family);
    if (!r) throw new Error("no such household in the fake");
    return r;
  }

  sealed(familyId: string): Promise<StoredKey | null> {
    this.calls.push(`sealed`);
    const r = this.rows.get(familyId);
    return Promise.resolve(r ? { ...r } : null);
  }

  store(familyId: string, sealed: string, kekId: string, last4: string) {
    this.calls.push(`store ${kekId}`);
    if (this.failStore) return Promise.reject(new Error("store failed"));
    this.rows.set(familyId, { sealed, kekId, state: "set", last4 });
    return Promise.resolve();
  }

  mark(familyId: string, state: Exclude<KeyState, "none">) {
    this.calls.push(`mark ${state}`);
    const r = this.rows.get(familyId);
    if (r && r.sealed !== null && r.state !== state) r.state = state;
    return Promise.resolve();
  }

  clear(familyId: string) {
    this.calls.push(`clear`);
    this.rows.set(familyId, {
      sealed: null,
      kekId: null,
      state: "none",
      last4: null,
    });
    return Promise.resolve();
  }
}

/** The caller is in {@link FAMILY} through {@link HOME}, and nowhere else. */
export function fakeFamilyOf(
  req: Request,
  homeId: string,
): Promise<string | null> {
  const signedIn = (req.headers.get("Authorization") ?? "").startsWith(
    "Bearer ",
  );
  return Promise.resolve(signedIn && homeId === HOME ? FAMILY : null);
}

/** A whole wiring over the fake, with the given slots and environment. */
export function fakeWiring(
  doors: FakeDoors,
  keks: Keks,
  env: Record<string, string> = {},
): KeyWiring {
  return {
    familyOf: fakeFamilyOf,
    doors,
    keks: () => Promise.resolve(keks),
    env: (name) => env[name],
  };
}

/** A bearer token in the gateway's shape whose claim names `home`. */
export function bearerFor(home: string, sub = "user-1"): string {
  const seg = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/\+/g, "-").replace(/\//g, "_").replace(
      /=+$/,
      "",
    );
  return `Bearer ${seg({ alg: "ES256", typ: "JWT" })}.${
    seg({ sub, household_id: home })
  }.sig-not-checked-here`;
}
