// The household's key at a Claude door (plan 0068). Each of the doors
// (`import-recipe`, `import-receipt`, `read-label`, `ask`, `feast`, and
// `feast-plan` by the household its run belongs to) opens the household key
// here before it builds its adapter, and wraps that
// adapter so what Anthropic says of the key is written back to the household's
// state:
//
//   no key                → `no_key` (403), before any model call
//   no KEK opens it       → `key_unreadable` (403), and marked `unreadable`
//   401/403 from Claude   → `key_refused`, and marked `refused`
//   credit too low        → `no_credit`, and marked `no_credit`
//   429/529               → `busy`; the state is left as it was
//   a call that succeeds  → a `refused`/`no_credit`/`unreadable` state is
//                           cleared back to `set`
//
// The words and statuses are `failures.ts`'s; the codes are the plan's fixed
// contract. The plain key lives in memory for one request and goes nowhere
// but the adapter's `x-api-key` header.

import type { Caller } from "./auth.ts";
import {
  type Keks,
  keksFromEnv,
  type KeyDoors,
  type KeyState,
  openFamilyKey,
} from "./claude_key.ts";
import { restFamilyOf, restKeyDoors } from "./claude_key_rest.ts";
import {
  claudeKeyFailure,
  failureBody,
  keyFailure,
  type KeyFailureCode,
} from "./failures.ts";
import { ProviderHttpError } from "./adapters/http.ts";

/** Where a door finds the household and its key. Fakes in tests. */
export interface KeyWiring {
  /** The caller's household (family id), or null when it is not theirs. */
  familyOf(req: Request, homeId: string): Promise<string | null>;
  doors: KeyDoors;
  keks(): Promise<Keks>;
}

/** The production wiring: the REST doors and the KEKs from the secrets. */
export function liveKeyWiring(): KeyWiring {
  return {
    familyOf: restFamilyOf(),
    doors: restKeyDoors(),
    keks: () => keksFromEnv(),
  };
}

/** A door that may call Claude, with the key it may call with. */
export interface OpenDoor {
  apiKey: string;
  familyId: string;
  /** Wraps an adapter so its outcomes are written back to the key's state. */
  watch<T extends object>(adapter: T): T;
}

/** A door that may not, and the response that says why. */
export interface ClosedDoor {
  status: number;
  body: { error: string; code?: string };
}

const closed = (code: KeyFailureCode): ClosedDoor => {
  const f = keyFailure(code);
  return { status: f.status, body: failureBody(f) };
};

/** Every occurrence of `secret` in `text`, blanked. */
function blank(text: string, secret: string): string {
  return secret === "" ? text : text.split(secret).join("[redacted]");
}

/**
 * The thrown thing, with the key blanked out of anything a log or an error
 * body could later print. A transport that echoed its request would otherwise
 * carry the `x-api-key` header into `failureFor`'s log line.
 */
function scrub(e: unknown, apiKey: string): unknown {
  if (e instanceof ProviderHttpError) {
    if (!e.message.includes(apiKey) && !e.body.includes(apiKey)) return e;
    return new ProviderHttpError(e.provider, e.status, blank(e.body, apiKey));
  }
  if (e instanceof Error) {
    const text = `${e.message}\n${e.stack ?? ""}`;
    if (!text.includes(apiKey)) return e;
    const clean = new Error(blank(e.message, apiKey));
    clean.name = e.name;
    clean.stack = blank(e.stack ?? "", apiKey);
    return clean;
  }
  return typeof e === "string" ? blank(e, apiKey) : e;
}

/**
 * Opens the caller's household key, or says why the door is closed. Never
 * throws: a misconfigured server (no KEK, no REST credentials) or a database
 * that did not answer is a 500 whose detail goes to the log.
 */
export async function openClaudeDoor(
  req: Request,
  caller: Caller,
  wiring: KeyWiring,
  fn: string,
): Promise<OpenDoor | ClosedDoor> {
  let familyId: string | null;
  try {
    familyId = await wiring.familyOf(req, caller.householdId);
  } catch (e) {
    return misconfigured(fn, e);
  }
  if (!familyId) {
    return {
      status: 403,
      body: { error: "this account is not in that household" },
    };
  }
  return await openFamilyDoor(familyId, wiring, fn);
}

/**
 * Opens household [familyId]'s key, or says why the door is closed: the
 * server's own door, for work no caller is waiting on (`feast-plan`), where
 * the household comes from the row being worked on. Never throws.
 */
export async function openFamilyDoor(
  familyId: string,
  wiring: Pick<KeyWiring, "doors" | "keks">,
  fn: string,
): Promise<OpenDoor | ClosedDoor> {
  try {
    const keks = await wiring.keks();
    const opened = await openFamilyKey(familyId, wiring.doors, keks, fn);
    // No key is no key: there is no server key to fall back on.
    if (opened.kind === "none") return closed("no_key");
    if (opened.kind === "unreadable") return closed("key_unreadable");
    const { apiKey, state } = opened;
    return {
      apiKey,
      familyId,
      watch: (adapter) =>
        watchKey(adapter, apiKey, familyId, state, wiring, fn),
    };
  } catch (e) {
    return misconfigured(fn, e);
  }
}

function misconfigured(fn: string, e: unknown): ClosedDoor {
  console.error(
    `${fn}: the household's Claude key could not be read: ${
      e instanceof Error ? `${e.name}: ${e.message}` : "unknown failure"
    }`,
  );
  return { status: 500, body: { error: `${fn} is not configured` } };
}

/** Narrows {@link openClaudeDoor}'s answer. */
export function isClosed(d: OpenDoor | ClosedDoor): d is ClosedDoor {
  return "body" in d;
}

/**
 * The adapter, with every method that returns a promise watched: a success
 * clears a failing state back to `set` (once), a refusal or an empty balance
 * is marked, and whatever is thrown has the key blanked out of it. Methods run
 * on the real adapter, so its private fields and observers work as before.
 */
function watchKey<T extends object>(
  adapter: T,
  apiKey: string,
  familyId: string,
  opened: KeyState,
  wiring: Pick<KeyWiring, "doors">,
  fn: string,
): T {
  let state = opened;
  const mark = async (next: "set" | "refused" | "no_credit") => {
    if (state === next) return;
    state = next;
    try {
      await wiring.doors.mark(familyId, next);
    } catch (e) {
      console.error(
        `${fn}: household ${familyId}: could not mark its key ${next} (${
          e instanceof Error ? e.name : "unknown"
        })`,
      );
    }
  };
  return new Proxy(adapter, {
    get(target, prop) {
      const value = Reflect.get(target, prop, target);
      if (typeof value !== "function") return value;
      return (...args: unknown[]) => {
        const out = value.apply(target, args);
        if (!(out instanceof Promise)) return out;
        return out.then(
          async (result) => {
            await mark("set");
            return result;
          },
          async (e) => {
            const code = claudeKeyFailure(e);
            if (code === "key_refused") await mark("refused");
            if (code === "no_credit") await mark("no_credit");
            throw scrub(e, apiKey);
          },
        );
      };
    },
  });
}
