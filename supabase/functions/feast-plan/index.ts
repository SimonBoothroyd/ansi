// Edge function: feast-plan, the feast planner on the server (plan 0070,
// slice 9).
//
// A phone asks for a plan by inserting a `feast_run` and its dishes, and
// leaves. Each committed change to a run (migration 0069) calls this door
// through `pg_net` with the run's id, and the watchdog (pg_cron, every
// minute) calls it again for a step that stalled. The door answers 202 at
// once and runs one step (`step.ts`) in the background: at most one model
// call, committed with its spend, and the next step kicked by that commit.
// Nothing here waits on a phone: a question pauses the run, and a cook's
// answer, from any device, is a `feast_run_reply` row that kicks it on.
//
// **The caller** is the database, not a person: `verify_jwt` is off, and the
// door wants the shared secret (`x-feast-plan-secret`, the Vault's
// `feast_plan_secret`, the function's `FEAST_PLAN_SECRET`). Anything else
// is a 401 that touches nothing.

import { type FeastPlanDeps, feastPlanStep } from "./step.ts";

export const SECRET_HEADER = "x-feast-plan-secret";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** What the door needs: the secret it wants, the step's seams, and the
 *  runtime's way to keep working after the answer has gone. */
export interface FeastPlanDoor {
  secret: string | null;
  deps(): FeastPlanDeps;
  /** `EdgeRuntime.waitUntil` in production; a test awaits the promise. */
  waitUntil(work: Promise<unknown>): void;
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

/** Equal strings, compared in a time that does not say how much matched. */
export function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

export function makeHandler(door: FeastPlanDoor) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json(405, { error: "POST only" });
    const given = req.headers.get(SECRET_HEADER) ?? "";
    if (!door.secret || given === "" || !sameSecret(given, door.secret)) {
      await req.body?.cancel();
      return json(401, { error: "not the database" });
    }
    let runId: unknown;
    try {
      runId = (await req.json())?.run_id;
    } catch {
      return json(400, { error: "expected {run_id}" });
    }
    if (typeof runId !== "string" || !UUID.test(runId)) {
      return json(400, { error: "expected {run_id}" });
    }
    let deps: FeastPlanDeps;
    try {
      deps = door.deps();
    } catch (e) {
      console.error(
        `feast-plan: wiring failed: ${
          e instanceof Error ? `${e.name}: ${e.message}` : "unknown"
        }`,
      );
      return json(500, { error: "feast-plan is not configured" });
    }
    door.waitUntil(feastPlanStep(runId, deps));
    return json(202, { run_id: runId });
  };
}

if (import.meta.main) {
  // Not a top-level await: `live.ts` imports back from this module, so awaiting
  // here deadlocks module evaluation and the worker never boots.
  import("./live.ts").then((m) => m.serveFeastPlan());
}
