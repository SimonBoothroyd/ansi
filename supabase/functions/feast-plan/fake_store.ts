// An in-memory run store for the step's tests: `store_sql.ts`'s contract
// over maps, with the database's kicks recorded instead of sent. Its leases
// are the SQL's: held by id, lapsing on the fake clock.

import type {
  DishRow,
  FeastRunStore,
  MessageRow,
  PlanWrite,
  ReplyRow,
  RunError,
  RunRow,
  RunState,
} from "./run.ts";
import { RUNNABLE } from "./run.ts";

interface Leased {
  lease: string | null;
  until: number;
}

export interface FakeRun {
  row: RunRow;
  lease: Leased;
  step: number;
  created: number;
  feastDeleted?: boolean;
  /** `YYYY-MM-DD`. */
  day: string;
}

export interface FakeDish {
  row: DishRow & { took_ms?: number; error?: RunError | null };
  lease: Leased;
  runId: string;
}

export class FakeStore implements FeastRunStore {
  runs = new Map<string, FakeRun>();
  dishes = new Map<string, FakeDish>();
  messages = new Map<string, MessageRow[]>();
  replies = new Map<string, (ReplyRow & { applied: boolean })[]>();
  /** familyId → key → breakdown. */
  breakdowns = new Map<string, Map<string, Record<string, unknown>>>();
  /** How many times a breakdown was written, by key. */
  breakdownWrites = new Map<string, number>();
  plans = new Map<string, PlanWrite & { at: number }>();
  /** feastId → the member planning it, or absent. */
  markers = new Map<string, string>();
  /** Every run kicked by a commit, in order. */
  kicks: string[] = [];

  constructor(readonly clock: { now: number }, readonly familyId = "fam-1") {}

  addRun(
    row: Partial<RunRow> & { id: string; feast_id: string },
    day = "2099-12-25",
  ): FakeRun {
    const run: FakeRun = {
      row: {
        household_id: "home-1",
        fingerprint: "f".repeat(64),
        inputs: { dishes: 0 },
        requested_by: "member-1",
        requested_device: "Ada's phone",
        status: "queued",
        round: 1,
        turns: 0,
        spent_usd: 0,
        carried_usd: 0,
        cap_usd: 5,
        setup: null,
        question: null,
        answers: [],
        best_plan: null,
        best_violations: null,
        error: null,
        started_at: null,
        planning_started_at: null,
        finished_at: null,
        asked_at: null,
        reminded_at: null,
        attempts: 0,
        ...row,
      },
      lease: { lease: null, until: 0 },
      step: 0,
      created: this.runs.size,
      day,
    };
    this.runs.set(row.id, run);
    this.kicks.push(row.id);
    return run;
  }

  addDish(runId: string, idx: number, payload: Record<string, unknown>) {
    const id = `${runId}-d${idx}`;
    this.dishes.set(id, {
      runId,
      lease: { lease: null, until: 0 },
      row: {
        id,
        idx,
        dish: String(payload.dish),
        title: String(payload.dish),
        recipe_id: null,
        payload,
        breakdown_key: null,
        status: "waiting",
        spent_usd: 0,
        attempts: 0,
      },
    });
    this.kicks.push(runId);
  }

  reply(runId: string, r: Omit<ReplyRow, "id"> & { id?: string }) {
    const list = this.replies.get(runId) ?? [];
    const id = r.id ?? `reply-${list.length}`;
    if (list.some((x) => x.id === id)) return; // insert-once
    list.push({ ...r, id, applied: false });
    this.replies.set(runId, list);
    this.kicks.push(runId);
  }

  run(id: string): RunRow {
    return this.runs.get(id)!.row;
  }

  dishesOf(runId: string): FakeDish["row"][] {
    return [...this.dishes.values()].filter((d) => d.runId === runId)
      .map((d) => d.row).sort((a, b) => a.idx - b.idx);
  }

  #free(l: Leased) {
    return l.until <= this.clock.now;
  }

  claim(runId: string, lease: string): Promise<RunState | null> {
    const run = this.runs.get(runId);
    if (!run || !this.#free(run.lease)) return Promise.resolve(null);
    run.lease = { lease, until: this.clock.now + 420_000 };
    run.row.attempts += 1;
    const earlier = [...this.runs.values()].filter((o) =>
      o.row.feast_id === run.row.feast_id && o !== run &&
      o.created < run.created
    );
    const lastPlanned = Math.max(
      -1,
      ...earlier.filter((o) => ["ready", "kept"].includes(o.row.status))
        .map((o) => o.created),
    );
    const since = earlier.filter((o) => o.created > lastPlanned);
    return Promise.resolve(structuredClone({
      run: run.row,
      familyId: this.familyId,
      feast: {
        name: "Sunday lunch",
        day: run.day,
        deleted: !!run.feastDeleted,
      },
      dishes: this.dishesOf(runId),
      messages: this.messages.get(runId) ?? [],
      replies: (this.replies.get(runId) ?? []).filter((r) => !r.applied)
        .map(({ applied: _, ...r }) => r),
      priorSpent: since.reduce((s, o) => s + o.row.spent_usd, 0),
      priorCap: since.length ? since[since.length - 1].row.cap_usd : null,
    }));
  }

  commit(
    state: RunState,
    lease: string,
    c: import("./run.ts").RunCommit,
  ): Promise<boolean> {
    const run = this.runs.get(state.run.id)!;
    if (run.lease.lease !== lease) return Promise.resolve(false);
    Object.assign(run.row, structuredClone(c.set));
    run.row.spent_usd += c.spend ?? 0;
    run.row.turns += c.turns ?? 0;
    if (c.progress) {
      run.step += 1;
      run.row.attempts = 0;
      if (!("error" in c.set)) run.row.error = null;
    } else {
      run.row.attempts = Math.max(0, run.row.attempts - 1);
    }
    run.lease = { lease: null, until: 0 };
    const msgs = this.messages.get(run.row.id) ?? [];
    for (const m of c.messages ?? []) {
      if (!msgs.some((x) => x.seq === m.seq)) msgs.push(structuredClone(m));
    }
    this.messages.set(run.row.id, msgs);
    for (const d of c.dishes ?? []) {
      const dish = this.dishes.get(d.id)!;
      Object.assign(dish.row, d.set);
      dish.lease = { lease: null, until: 0 };
    }
    for (const r of this.replies.get(run.row.id) ?? []) {
      if (c.repliesApplied?.includes(r.id)) r.applied = true;
    }
    if (c.replaceOthers) {
      for (const o of this.runs.values()) {
        if (
          o !== run && o.row.feast_id === run.row.feast_id &&
          o.created < run.created &&
          !["ready", "kept", "replaced"].includes(o.row.status)
        ) {
          o.row.status = "replaced";
          o.row.question = null;
        }
      }
    }
    if (c.plan) {
      this.plans.set(run.row.feast_id, {
        ...structuredClone(c.plan),
        at: this.clock.now,
      });
      this.markers.delete(run.row.feast_id);
    } else if (c.marker === "clear") {
      this.markers.delete(run.row.feast_id);
    } else if (c.marker === "set" && run.row.requested_by) {
      this.markers.set(run.row.feast_id, run.row.requested_by);
    }
    if (c.progress && RUNNABLE.includes(run.row.status)) {
      this.kicks.push(run.row.id);
    }
    return Promise.resolve(true);
  }

  release(
    runId: string,
    lease: string,
    opts: { counted: boolean; retryInMs?: number; error?: RunError },
  ): Promise<void> {
    const run = this.runs.get(runId)!;
    if (run.lease.lease !== lease) return Promise.resolve();
    run.lease = {
      lease: null,
      until: opts.retryInMs ? this.clock.now + opts.retryInMs : 0,
    };
    if (!opts.counted) run.row.attempts = Math.max(0, run.row.attempts - 1);
    if (opts.error) run.row.error = opts.error;
    return Promise.resolve();
  }

  cached(familyId: string, keys: string[]) {
    const mine = this.breakdowns.get(familyId) ?? new Map();
    const out = new Map<string, Record<string, unknown>>();
    for (const k of keys) if (mine.has(k)) out.set(k, mine.get(k)!);
    return Promise.resolve(out);
  }

  claimDishes(runId: string, lease: string, parallel: number) {
    const mine = [...this.dishes.values()].filter((d) => d.runId === runId)
      .sort((a, b) => a.row.idx - b.row.idx);
    const going =
      mine.filter((d) =>
        d.row.status === "going" && d.lease.until > this.clock.now
      ).length;
    const next = mine.filter((d) =>
      ["waiting", "going"].includes(d.row.status) &&
      d.lease.until <= this.clock.now
    ).slice(0, Math.max(0, parallel - going));
    for (const d of next) {
      d.row.status = "going";
      d.row.attempts += 1;
      d.lease = { lease, until: this.clock.now + 420_000 };
    }
    return Promise.resolve(next.map((d) => structuredClone(d.row)));
  }

  money(runId: string) {
    const r = this.runs.get(runId)?.row;
    return Promise.resolve(
      r
        ? {
          status: r.status,
          spent_usd: r.spent_usd,
          carried_usd: r.carried_usd,
          cap_usd: r.cap_usd,
        }
        : null,
    );
  }

  commitDish(
    runId: string,
    dishId: string,
    lease: string,
    c: import("./run.ts").DishCommit,
  ): Promise<boolean> {
    const dish = this.dishes.get(dishId)!;
    if (dish.lease.lease !== lease) return Promise.resolve(false);
    Object.assign(dish.row, c.set);
    dish.row.spent_usd += c.spend ?? 0;
    dish.lease = { lease: null, until: 0 };
    const run = this.runs.get(runId)!;
    run.row.spent_usd += c.spend ?? 0;
    let moved = true;
    if (c.run) {
      moved = run.row.status === "recipes";
      if (moved) {
        Object.assign(run.row, c.run);
        this.markers.delete(run.row.feast_id);
      }
    }
    if (c.breakdown) {
      const mine = this.breakdowns.get(this.familyId) ?? new Map();
      if (!mine.has(c.breakdown.key)) {
        mine.set(c.breakdown.key, c.breakdown.breakdown);
      }
      this.breakdowns.set(this.familyId, mine);
      this.breakdownWrites.set(
        c.breakdown.key,
        (this.breakdownWrites.get(c.breakdown.key) ?? 0) + 1,
      );
    }
    if (dish.row.status !== "going") this.kicks.push(runId);
    return Promise.resolve(moved);
  }

  releaseDish(dishId: string, lease: string, opts: { retryInMs?: number }) {
    const dish = this.dishes.get(dishId)!;
    if (dish.lease.lease !== lease) return Promise.resolve();
    dish.row.status = "waiting";
    dish.lease = {
      lease: null,
      until: opts.retryInMs ? this.clock.now + opts.retryInMs : 0,
    };
    if (!opts.retryInMs) dish.row.attempts = Math.max(0, dish.row.attempts - 1);
    return Promise.resolve();
  }

  endLeases(leases: string[]) {
    for (const x of [...this.runs.values(), ...this.dishes.values()]) {
      if (x.lease.lease && leases.includes(x.lease.lease)) {
        x.lease.until = this.clock.now - 1;
      }
    }
    return Promise.resolve();
  }
}
