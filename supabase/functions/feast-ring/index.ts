// `feast-ring`: a feast's timers, rung on every device of the home as they
// end, and what is due to go in that nobody has started (exec plan 0070). Called by Postgres, never by the app:
// `feast_rings_kick()` (pg_cron, every ten seconds) posts here through pg_net
// when a timer has just ended and no push has rung it.
//
//   POST {}  with `x-ring-secret`  → claims every ring due
//                                    (`feast_ring_claim()`), sends each to the
//                                    feast's home (`_shared/push.ts`), marks
//                                    it sent; 200 {rings, sent, gone, failed}
//
// Deployed with no JWT check: the secret, `FEAST_RING_SECRET`, is the whole
// door, the same value Vault holds as `feast_ring_secret`. A ring every
// device failed to take is left claimed, and taken again after 30 s while it
// is under five minutes late. `live.ts` wires Postgres and the push services;
// this file is the pure spine.

import { jsonResponse } from "../_shared/http_edge.ts";
import {
  FEAST_START_KIND,
  FEAST_TIMER_KIND,
  type PushMessage,
  type PushReport,
} from "../_shared/push.ts";

/** One timer's end, or one thing due to go in, as `feast_ring_claim()` returns it. */
export interface Ring {
  household_id: string;
  feast_id: string;
  task_id: string;
  plan_planned_at: Date;
  ends_at: Date;
  label: string;
  dish_title: string;
  next_label: string | null;
  feast_name: string;
  /** `timer`: it ran its time. `start`: due to go in, and not said to be. */
  kind: "timer" | "start";
  /** What its button says: *It's out*, *It's in*, *Done*. */
  does: string;
}

/** The injected collaborators: `live.ts`'s, fakes in tests. */
export interface RingDeps {
  /** `FEAST_RING_SECRET`; null when unset, which refuses every call. */
  secret: string | null;
  claim(): Promise<Ring[]>;
  sent(ring: Ring): Promise<void>;
  send(message: PushMessage): Promise<PushReport>;
}

/** The key a feast task's timer is held under on a device (`feastTimerId`). */
export function feastTimerId(feastId: string, taskId: string): string {
  return `feast:${feastId}:${taskId}`;
}

/**
 * A timer done, in plain words, as the board draws it: the dish when the
 * job is named for it (*Nut roast in the oven* → *Nut roast is done*), else
 * the job itself (*Tins heating is done*).
 */
export function doneTitle(label: string, dishTitle: string): string {
  const dish = dishTitle.trim();
  const words = label.trim();
  const named = dish !== "" &&
    words.toLowerCase().startsWith(dish.toLowerCase()) &&
    (words.length === dish.length || /\s/.test(words[dish.length]));
  const subject = named ? sentence(dish) : sentence(words);
  return `${subject} ${plural(subject) ? "are" : "is"} done`;
}

/** First letter up, the rest as a sentence has it. */
function sentence(text: string): string {
  const lower = text.toLowerCase();
  return lower.charAt(0).toUpperCase() + lower.slice(1);
}

/** Whether the words name more than one: their last word ends in a lone s. */
function plural(text: string): boolean {
  const last = text.split(/\s+/).pop() ?? "";
  return /[^s]s$/i.test(last) && !/(ing|ss)$/i.test(last);
}

/**
 * What a timer done says: the timer or its dish in plain words, then the
 * dish's next job, what to do now (else the dish); the feast's name heads it
 * (`feast_name`). Its button (`does`) says what the step's own button does.
 *
 * Something due that nobody has said is in asks for it: the step in the
 * plan's words, and the button that says it is.
 */
export function ringMessage(ring: Ring): PushMessage {
  const timerId = feastTimerId(ring.feast_id, ring.task_id);
  if (ring.kind === "start") {
    // The key the app's own prompt goes under, so the two are never both up.
    const key = `${timerId}:start`;
    return {
      householdId: ring.household_id,
      kind: FEAST_START_KIND,
      title: ring.label,
      body: `${ring.dish_title} · tap “${ring.does}” once it is`,
      data: {
        feast_id: ring.feast_id,
        task_id: ring.task_id,
        route: `/feasts/${ring.feast_id}`,
        feast_name: ring.feast_name,
        does: ring.does,
      },
      collapseKey: key,
      ttlSeconds: 300,
    };
  }
  return {
    householdId: ring.household_id,
    kind: FEAST_TIMER_KIND,
    title: doneTitle(ring.label, ring.dish_title),
    body: ring.next_label ?? ring.dish_title,
    data: {
      timer_id: timerId,
      feast_id: ring.feast_id,
      task_id: ring.task_id,
      ends_at: ring.ends_at.toISOString(),
      route: `/feasts/${ring.feast_id}`,
      feast_name: ring.feast_name,
      does: ring.does,
    },
    collapseKey: timerId,
    ttlSeconds: 300,
  };
}

/** Equal in time whatever the strings, so the secret cannot be guessed by it. */
export function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

/** Builds the HTTP handler over injected `deps`. */
export function makeHandler(
  deps: RingDeps,
): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method !== "POST") {
      return jsonResponse(405, { error: "POST only" });
    }
    const given = req.headers.get("x-ring-secret");
    if (!deps.secret || !given || !sameSecret(given, deps.secret)) {
      return jsonResponse(401, { error: "not the ring's caller" });
    }
    await req.body?.cancel();
    let rings: Ring[];
    try {
      rings = await deps.claim();
    } catch (e) {
      console.error("feast-ring: the rings could not be read", {
        error: e instanceof Error ? e.name : "unknown",
      });
      return jsonResponse(503, { error: "the rings could not be read" });
    }
    const total = { rings: rings.length, sent: 0, gone: 0, failed: 0 };
    for (const ring of rings) {
      try {
        const report = await deps.send(ringMessage(ring));
        total.sent += report.sent;
        total.gone += report.gone;
        total.failed += report.failed;
        // Taken again in 30 s when no device took it and one might.
        if (report.sent === 0 && report.failed > 0) continue;
        await deps.sent(ring);
      } catch (e) {
        console.error("feast-ring: a ring was not sent", {
          feast: ring.feast_id,
          error: e instanceof Error ? e.name : "unknown",
        });
      }
    }
    return jsonResponse(200, total);
  };
}

if (import.meta.main) {
  // Not a top-level await: `live.ts` imports back from this module.
  import("./live.ts").then((m) => m.serveRing());
}
