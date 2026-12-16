// Production wiring for `feast-plan`: the run store over Postgres
// (`SUPABASE_DB_URL`, the service role), the household's own key opened by
// the run's household (`openFamilyDoor`), the app's compiled Dart, the home's
// devices told by push (`_shared/push.ts`), the shared secret, and
// `EdgeRuntime.waitUntil`. When the worker is told it is shutting down, the
// leases it holds end at once, so the watchdog retries their steps within the
// minute instead of after the lease.

import postgres from "postgres";
import { ClaudeFeastAdapter } from "../_shared/adapters/claude_feast.ts";
import {
  isClosed,
  liveKeyWiring,
  openFamilyDoor,
} from "../_shared/claude_door.ts";
import {
  type FeastRunNotifier,
  pushFeastRunNotifier,
} from "../_shared/feast_run_notify.ts";
import {
  type PushDeps,
  pushDepsFrom,
  sendToHousehold,
} from "../_shared/push.ts";
import type { FeastAdapter } from "../_shared/feast_types.ts";
import { bundledFeastDomain } from "./domain.ts";
import { makeHandler } from "./index.ts";
import { scriptedFeastAdapterFromEnv } from "./scripted.ts";
import { type FeastPlanDeps, type OpenModel } from "./step.ts";
import { type Query, sqlFeastRunStore } from "./store_sql.ts";

declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void };

// A step needs one connection at a time, and up to three recipes commit at
// once. `prepare: false` keeps it to a transaction-mode pooler.
const POOL_MAX = 4;

let pool: ReturnType<typeof postgres> | null = null;

function sql() {
  if (!pool) {
    const url = Deno.env.get("SUPABASE_DB_URL");
    if (!url || url.trim() === "") {
      throw new Error("SUPABASE_DB_URL is not set");
    }
    pool = postgres(url, { prepare: false, max: POOL_MAX });
  }
  const p = pool;
  const query = (run: typeof p): Query => (text, params = []) =>
    run.unsafe(text, params as never[]) as unknown as Promise<never[]>;
  return {
    query: query(p),
    begin: <T>(fn: (tx: Query) => Promise<T>) =>
      p.begin((tx: unknown) => fn(query(tx as typeof p))) as Promise<T>,
  };
}

/** The household's model: the script when the local switch is on, else
 *  Claude on the household's own key. */
function openModel(): OpenModel {
  const scripted = scriptedFeastAdapterFromEnv();
  if (scripted) return () => Promise.resolve(scripted);
  const wiring = liveKeyWiring();
  return async (familyId) => {
    const door = await openFamilyDoor(familyId, wiring, "feast-plan");
    if (isClosed(door)) {
      const code = door.body.code;
      if (code) return { code: code as never };
      throw new Error(door.body.error);
    }
    return door.watch(
      new ClaudeFeastAdapter({ apiKey: door.apiKey }),
    ) as FeastAdapter;
  };
}

const leases = new Set<string>();

// The push sender's deps, made once a worker: the services the function
// secrets configure (`_shared/push.ts`). A platform left unset counts its
// devices as failed and the step goes on.
let push: Promise<PushDeps> | null = null;

function notifier(): FeastRunNotifier {
  return pushFeastRunNotifier(async (message) => {
    push ??= pushDepsFrom(
      (name) => Deno.env.get(name),
      (text, params) => sql().query(text, params) as never,
    );
    return sendToHousehold(message, await push);
  });
}

function deps(): FeastPlanDeps {
  return {
    store: sqlFeastRunStore(sql()),
    domain: bundledFeastDomain,
    openModel: openModel(),
    notifier: notifier(),
    now: () => new Date(),
    newId: () => crypto.randomUUID(),
    leases,
  };
}

/** Starts the edge server. Called only from `index.ts`'s `import.meta.main`. */
export function serveFeastPlan(): void {
  addEventListener("beforeunload", () => {
    if (leases.size === 0 || !pool) return;
    // Best effort: the worker may be gone before it lands.
    sqlFeastRunStore(sql()).endLeases([...leases]).catch(() => {});
  });
  const handler = makeHandler({
    secret: Deno.env.get("FEAST_PLAN_SECRET") ?? null,
    deps,
    waitUntil: (work) => EdgeRuntime.waitUntil(work),
  });
  Deno.serve(handler);
}
