// Production wiring for `feast-ring`: a Postgres pool on `SUPABASE_DB_URL`
// (service role: `feast_ring_claim()`, `feast_ring_sent()` and the push
// sender's `push_devices_of()`), the push services the function secrets
// configure (`_shared/push.ts`), and `FEAST_RING_SECRET`.

import postgres from "postgres";
import {
  pushDepsFrom,
  type PushSql,
  sendToHousehold,
} from "../_shared/push.ts";
import { makeHandler, type Ring } from "./index.ts";

let pool: ReturnType<typeof postgres> | null = null;

function sql(): PushSql {
  if (!pool) {
    const url = Deno.env.get("SUPABASE_DB_URL");
    if (!url || url.trim() === "") {
      throw new Error("SUPABASE_DB_URL is not set");
    }
    // A handful of statements a call; `prepare: false` for a pooler.
    pool = postgres(url, { prepare: false, max: 2 });
  }
  const db = pool;
  return <T = Record<string, unknown>>(text: string, params: unknown[]) =>
    db.unsafe(text, params as never[]) as unknown as Promise<T[]>;
}

/** Starts the edge server. Called only from `index.ts`'s `import.meta.main`. */
export async function serveRing(): Promise<void> {
  const env = (name: string) => Deno.env.get(name);
  const push = await pushDepsFrom(env, (text, params) => sql()(text, params));
  const handler = makeHandler({
    secret: env("FEAST_RING_SECRET")?.trim() || null,
    claim: () => sql()<Ring>("select * from feast_ring_claim()", []),
    sent: async (ring) => {
      await sql()("select feast_ring_sent($1, $2, $3, $4)", [
        ring.feast_id,
        ring.task_id,
        ring.plan_planned_at,
        ring.ends_at,
      ]);
    },
    send: (message) => sendToHousehold(message, push),
  });
  Deno.serve(handler);
}
