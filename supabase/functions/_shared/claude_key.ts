// A household's own Claude key, sealed (plan 0068, ADR-0020 §9, the model's
// §6). Two locks: the ciphertext lives in Vault, behind four service-role
// doors (migration 0063), and the key-encryption key (KEK) that opens it lives
// only in the edge functions' secrets. Neither alone reads a key.
//
//   seal   AES-256-GCM through WebCrypto, a fresh 12-byte IV per seal, and the
//          household (family) id as additional data, so a ciphertext copied to
//          another household does not open.
//   slots  `CLAUDE_KEY_KEK_A` and `CLAUDE_KEY_KEK_B`, two equal slots, each
//          `k<N>:<base64 of 32 random bytes>`. Neither name means current:
//          whichever holds the HIGHER N seals, and either opens. A function
//          secret cannot be read back, so a rotation never moves a value: the
//          next KEK, under the next N, goes into the slot that does not seal
//          (cloud-setup §3b). The stored
//          `kek_id` names the KEK that sealed a key, and a key opened under
//          the older one is re-sealed under the current one as it is used.
//   lost   No slot opens it (the KEK was lost or retired): the household's state
//          becomes `unreadable`, which the app shows as "paste it again".
//
// THE RULE: nothing here logs, throws or returns a plain key, a sealed value
// or a KEK in a message. Errors name what failed, never with what.
// `_shared/no_secret_logs.test.ts` holds it for every function.

/** One KEK slot. Whichever slot holds the higher id seals. */
export const KEK_A_ENV = "CLAUDE_KEY_KEK_A";
/** The other KEK slot, its equal. */
export const KEK_B_ENV = "CLAUDE_KEY_KEK_B";
/** Both slots, in no order of meaning. */
export const KEK_SLOTS = [KEK_A_ENV, KEK_B_ENV] as const;

/** `family.ai_key_state`, as migration 0063 constrains it. */
export type KeyState = "none" | "set" | "refused" | "no_credit" | "unreadable";

/** One KEK slot: its id (stored beside each ciphertext) and the AES key. */
export interface Kek {
  id: string;
  key: CryptoKey;
}

/** The two KEKs. `current` (the higher id) seals; either opens its own. */
export interface Keks {
  current: Kek;
  previous: Kek | null;
}

/** A KEK secret that is missing or malformed: a server misconfiguration. */
export class KekConfigError extends Error {
  constructor(readonly envVar: string, why: string) {
    // Names the variable and the fault, never the value.
    super(`${envVar} ${why}`);
    this.name = "KekConfigError";
  }
}

const SEAL_VERSION = "v1";
const IV_BYTES = 12;
const KEK_BYTES = 32;
/** `k1`, `k2`, …: the number orders the slots. */
const KEK_ID = /^k([1-9][0-9]{0,8})$/;

function toBase64(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin);
}

function fromBase64(b64: string): Uint8Array<ArrayBuffer> | null {
  try {
    return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  } catch {
    return null;
  }
}

/** The additional data: the household's id, so a key opens only at home. */
function additionalData(familyId: string): Uint8Array<ArrayBuffer> {
  return new TextEncoder().encode(familyId.trim().toLowerCase());
}

/**
 * Reads one KEK secret, `<id>:<base64 of 32 bytes>`. Throws
 * {@link KekConfigError} naming the variable when the shape is wrong.
 */
export async function parseKek(envVar: string, raw: string): Promise<Kek> {
  const cut = raw.indexOf(":");
  if (cut <= 0) {
    throw new KekConfigError(envVar, "must read <id>:<base64 key>");
  }
  const id = raw.slice(0, cut).trim();
  if (!KEK_ID.test(id)) {
    throw new KekConfigError(envVar, "has an id that is not k<number>");
  }
  const bytes = fromBase64(raw.slice(cut + 1).trim());
  if (!bytes || bytes.length !== KEK_BYTES) {
    throw new KekConfigError(envVar, `must carry ${KEK_BYTES} base64 bytes`);
  }
  const key = await crypto.subtle.importKey(
    "raw",
    bytes,
    { name: "AES-GCM" },
    false,
    ["encrypt", "decrypt"],
  );
  bytes.fill(0);
  return { id, key };
}

/** A KEK id's number: what orders the two slots. */
function kekNumber(kek: Kek): number {
  return Number(KEK_ID.exec(kek.id)![1]);
}

/**
 * The two slots from the function secrets. The higher id seals. At least one
 * slot is required: with neither, nothing can be sealed, and a household's key
 * must not be marked unreadable because the server was misconfigured, so it
 * throws instead.
 */
export async function keksFromEnv(
  get: (name: string) => string | undefined = (n) => Deno.env.get(n),
): Promise<Keks> {
  const slots: Kek[] = [];
  for (const name of KEK_SLOTS) {
    const raw = (get(name) ?? "").trim();
    if (raw !== "") slots.push(await parseKek(name, raw));
  }
  if (slots.length === 0) {
    throw new KekConfigError(KEK_A_ENV, `is not set (nor ${KEK_B_ENV})`);
  }
  if (slots.length === 2 && slots[0].id === slots[1].id) {
    throw new KekConfigError(KEK_B_ENV, `has the same id as ${KEK_A_ENV}`);
  }
  slots.sort((a, b) => kekNumber(b) - kekNumber(a));
  return { current: slots[0], previous: slots[1] ?? null };
}

/** Seals a plain key for one household under one KEK. */
export async function sealKey(
  plain: string,
  familyId: string,
  kek: Kek,
): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(IV_BYTES));
  const body = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: additionalData(familyId) },
      kek.key,
      new TextEncoder().encode(plain),
    ),
  );
  const out = new Uint8Array(IV_BYTES + body.length);
  out.set(iv, 0);
  out.set(body, IV_BYTES);
  return `${SEAL_VERSION}:${toBase64(out)}`;
}

/**
 * Opens a sealed key, or `null` when this KEK and household do not open it (a
 * wrong KEK, another household's ciphertext, or a damaged value). Never
 * throws on a bad ciphertext.
 */
export async function openKey(
  sealed: string,
  familyId: string,
  kek: Kek,
): Promise<string | null> {
  const prefix = `${SEAL_VERSION}:`;
  if (!sealed.startsWith(prefix)) return null;
  const bytes = fromBase64(sealed.slice(prefix.length));
  if (!bytes || bytes.length <= IV_BYTES) return null;
  try {
    const plain = await crypto.subtle.decrypt(
      {
        name: "AES-GCM",
        iv: bytes.slice(0, IV_BYTES),
        additionalData: additionalData(familyId),
      },
      kek.key,
      bytes.slice(IV_BYTES),
    );
    return new TextDecoder().decode(plain);
  } catch {
    return null;
  }
}

/** The four characters the app shows: `set · ends in ab12`. */
export function last4(plain: string): string {
  return plain.slice(-4);
}

// --- The database half --------------------------------------------------------

/** What `claude_key_sealed(family)` returns for a live household. */
export interface StoredKey {
  sealed: string | null;
  kekId: string | null;
  state: KeyState;
  last4: string | null;
}

/**
 * The four service-role doors of migration 0063. The production binding is
 * `claude_key_rest.ts`; tests pass a fake.
 */
export interface KeyDoors {
  /** The household's sealed key; `null` for an unknown or deleted household. */
  sealed(familyId: string): Promise<StoredKey | null>;
  /** Stores a sealed key, replacing any before it, and marks it `set`. */
  store(
    familyId: string,
    sealed: string,
    kekId: string,
    last4: string,
  ): Promise<void>;
  /** Records what a call learned of a stored key. */
  mark(familyId: string, state: Exclude<KeyState, "none">): Promise<void>;
  /** Removes the key; the household reads `none`. */
  clear(familyId: string): Promise<void>;
}

/** What a function has to work with once it has looked. */
export type OpenedKey =
  | { kind: "key"; apiKey: string; state: KeyState }
  | { kind: "none" }
  | { kind: "unreadable" };

/**
 * Reads and opens a household's key. The KEK is the slot the stored id names;
 * a key under the previous slot is re-sealed under the current one before it
 * is used (a failed re-seal is logged and the call goes on). A key no slot
 * opens is marked `unreadable`.
 */
export async function openFamilyKey(
  familyId: string,
  doors: KeyDoors,
  keks: Keks,
  fn: string,
): Promise<OpenedKey> {
  const row = await doors.sealed(familyId);
  if (!row) return { kind: "none" };
  if (!row.sealed) {
    return row.state === "unreadable"
      ? { kind: "unreadable" }
      : { kind: "none" };
  }

  const slot = row.kekId === keks.current.id
    ? keks.current
    : row.kekId === keks.previous?.id
    ? keks.previous
    : null;
  const apiKey = slot ? await openKey(row.sealed, familyId, slot) : null;
  if (apiKey === null) {
    if (row.state !== "unreadable") {
      await doors.mark(familyId, "unreadable");
    }
    console.error(
      `${fn}: household ${familyId}: no KEK opens its Claude key (marked unreadable)`,
    );
    return { kind: "unreadable" };
  }

  if (slot !== keks.current) {
    try {
      const resealed = await sealKey(apiKey, familyId, keks.current);
      await doors.store(familyId, resealed, keks.current.id, last4(apiKey));
    } catch (e) {
      console.error(
        `${fn}: household ${familyId}: re-seal under the current KEK failed ` +
          `(${e instanceof Error ? e.name : "unknown"})`,
      );
    }
  }
  return { kind: "key", apiKey, state: row.state };
}
