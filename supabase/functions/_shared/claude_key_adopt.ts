// ONE RELEASE ONLY — the operator's key moves into the owner's household.
//
// Plan 0068, ship order step 2 (ADR-0020 §11). Until the reader release, every
// Claude door spent the server's `ANTHROPIC_API_KEY`, gated by the household
// allowlist `IMPORT_ALLOWED_HOUSEHOLDS`. A function secret cannot be read
// back, so the key moves inside the functions and nobody handles it: the first
// Claude call from an allowlisted household that has no key of its own seals
// the server's key exactly as `set-claude-key` does, stores it, and uses it.
// Then the operator unsets both secrets and this path can never fire again.
//
// THE WRITER RELEASE DELETES IT IN ONE GO: this file, `claude_key_adopt.test.ts`,
// and the one call in `claude_door.ts` marked "ADOPTION". Nothing else reads
// either variable (the replay locks read `ANTHROPIC_API_KEY` for a different
// reason, and stay).

import { type Kek, type KeyDoors, last4, sealKey } from "./claude_key.ts";

/** The comma-separated households (home ids) that may adopt the server's key. */
export const ALLOWLIST_ENV = "IMPORT_ALLOWED_HOUSEHOLDS";
/** The server's own Anthropic key, until it moves. */
export const OPERATOR_KEY_ENV = "ANTHROPIC_API_KEY";

type EnvGet = (name: string) => string | undefined;

/**
 * The parsed allowlist, or an empty set when it is unset or blank. Unlike the
 * old gate, unset admits NOBODY: adoption needs a household named.
 */
export function allowedHouseholds(
  get: EnvGet = (n) => Deno.env.get(n),
): Set<string> {
  return new Set(
    (get(ALLOWLIST_ENV) ?? "").split(",").map((s) => s.trim().toLowerCase())
      .filter((s) => s !== ""),
  );
}

export interface AdoptionArgs {
  /** The household (family) the key is stored for. */
  familyId: string;
  /** The home the caller's token names: the id the allowlist always held. */
  homeId: string;
  doors: KeyDoors;
  /** The current KEK. */
  kek: Kek;
  /** The function's name, for the one log line. */
  fn: string;
  get?: EnvGet;
}

/**
 * Seals and stores the server's key for an allowlisted household, and returns
 * it, or returns `null` when adoption does not apply. The caller has already
 * found that the household has no key of its own (state `none`), which is the
 * third condition.
 */
export async function adoptOperatorKey(
  args: AdoptionArgs,
): Promise<string | null> {
  const get = args.get ?? ((n: string) => Deno.env.get(n));
  const operatorKey = (get(OPERATOR_KEY_ENV) ?? "").trim();
  if (operatorKey === "") return null;
  const allowed = allowedHouseholds(get);
  const listed = allowed.has(args.homeId.trim().toLowerCase()) ||
    allowed.has(args.familyId.trim().toLowerCase());
  if (!listed) return null;

  const sealed = await sealKey(operatorKey, args.familyId, args.kek);
  await args.doors.store(
    args.familyId,
    sealed,
    args.kek.id,
    last4(operatorKey),
  );
  console.log(
    `${args.fn}: household ${args.familyId} adopted the server's Claude key ` +
      `(one-time move, plan 0068)`,
  );
  return operatorKey;
}
