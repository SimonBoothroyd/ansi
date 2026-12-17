// A feast run as `feast-plan` reads and writes it (migration 0069), and the
// store seam it goes through. Zero runtime imports beyond types, so a test's
// fake store and the SQL one share one contract.

import type { FeastViolation } from "./domain.ts";

export type RunStatus =
  | "queued"
  | "recipes"
  | "planning"
  | "asking"
  | "ready"
  | "not_quite"
  | "kept"
  | "capped"
  | "stopped"
  | "replaced";

export type DishStatus =
  | "waiting"
  | "going"
  | "done"
  | "done_before"
  | "failed";

/** The statuses a step is wanted in, unasked. */
export const RUNNABLE: readonly RunStatus[] = ["queued", "recipes", "planning"];

/**
 * Statuses an older run of the feast is tidied from as a new one starts:
 * only runs that have ended. A going run is never replaced here; that is
 * `feast_plan_start`'s (migration 0071), under the feast's lock, and only
 * for a *Start over* that names it.
 */
export const REPLACEABLE: readonly RunStatus[] = [
  "not_quite",
  "capped",
  "stopped",
];

/** The statuses a cook's *Stop planning* applies to. */
export const GOING: readonly RunStatus[] = [
  "queued",
  "recipes",
  "planning",
  "asking",
];

/** `{tool_use_id, topic, question, options}`: what the clash sheet shows. */
export interface RunQuestion {
  tool_use_id: string;
  topic: string;
  /** The stretch of the day it settles, `12:50–14:00`; empty when the
   *  model gave none. */
  when: string;
  question: string;
  /** Each a whole plan for the stretch: a label, a sentence, and a line per
   *  dish in it (none when the question moves no dish). */
  options: { label: string; description: string; lines: string[] }[];
}

/** One question answered, and who answered it. */
export interface RunAnswer {
  tool_use_id: string;
  topic: string;
  /** The question's stretch, carried so a later question's sheet can show
   *  what is settled; absent on answers from before it was asked for. */
  when?: string;
  answer: string;
  member_id: string | null;
}

/** Why a run stopped, in the words the app shows. */
export interface RunError {
  message: string;
  code: string;
}

export interface RunRow {
  id: string;
  household_id: string;
  feast_id: string;
  fingerprint: string;
  inputs: Record<string, unknown>;
  requested_by: string | null;
  requested_device: string | null;
  status: RunStatus;
  round: number;
  turns: number;
  spent_usd: number;
  carried_usd: number;
  cap_usd: number;
  setup: Record<string, unknown> | null;
  question: RunQuestion | null;
  answers: RunAnswer[];
  best_plan: Record<string, unknown> | null;
  best_violations: FeastViolation[] | null;
  error: RunError | null;
  started_at: string | null;
  planning_started_at: string | null;
  finished_at: string | null;
  asked_at: string | null;
  reminded_at: string | null;
  attempts: number;
}

export interface DishRow {
  id: string;
  idx: number;
  dish: string;
  title: string;
  recipe_id: string | null;
  payload: Record<string, unknown>;
  breakdown_key: string | null;
  status: DishStatus;
  spent_usd: number;
  attempts: number;
}

export interface MessageRow {
  seq: number;
  role: "user" | "assistant";
  content: unknown;
  usage: Record<string, unknown> | null;
}

export type ReplyKind =
  | "answer"
  | "keep_planning"
  | "use_as_is"
  | "stop"
  | "allow_more"
  | "try_again";

export interface ReplyRow {
  id: string;
  kind: ReplyKind;
  tool_use_id: string | null;
  round: number | null;
  answer: string | null;
  member_id: string | null;
}

/** What the step needs of the feast the run plans. */
export interface FeastFacts {
  name: string;
  /** `YYYY-MM-DD`. */
  day: string;
  deleted: boolean;
}

/** Everything one step reads, as it stood when its lease was claimed. */
export interface RunState {
  run: RunRow;
  /** The household (`family`) whose key pays and whose cache it reads. */
  familyId: string;
  feast: FeastFacts | null;
  dishes: DishRow[];
  messages: MessageRow[];
  /** Replies not yet acted on, oldest first. */
  replies: ReplyRow[];
  /** What the earlier runs of this feast cost since it was last planned
   *  (*Start over* keeps the spend): the new run's `carried_usd`. */
  priorSpent: number;
  /** The cap of the newest of those runs, which a new run starts from (an
   *  *Allow another $5* is the feast's); null for none. */
  priorCap: number | null;
}

/** A plan kept for the feast (`feast_plan`), as the old builds read it. */
export interface PlanWrite {
  plan: Record<string, unknown>;
  setup: Record<string, unknown>;
  fingerprint: string;
  clashes: FeastViolation[] | null;
  spentUsd: number;
  plannedBy: string | null;
}

/** What one step changes, in one transaction, held to the step's lease. */
export interface RunCommit {
  /** Columns of `feast_run` to set. */
  set: Partial<RunRow>;
  /** Added to `spent_usd`. */
  spend?: number;
  /** Added to `turns`. */
  turns?: number;
  /** The step moved the run: `step` goes up (which kicks the next while
   *  it is going) and `attempts` back to none. Otherwise the step's claim
   *  is not counted against it. */
  progress: boolean;
  messages?: MessageRow[];
  dishes?: {
    id: string;
    set: Partial<DishRow> & { error?: RunError | null };
  }[];
  repliesApplied?: string[];
  plan?: PlanWrite;
  /** The old builds' under-way marker on `feast_plan`. */
  marker?: "set" | "clear";
  /** Every older run of this feast that has ended is marked replaced. */
  replaceOthers?: boolean;
}

/** One breakdown answered, to be kept for the household. */
export interface BreakdownWrite {
  key: string;
  recipeId: string | null;
  servings: number;
  schemaVersion: number;
  model: string;
  breakdown: Record<string, unknown>;
}

/** What a recipe's step changes, held to the dish's lease. */
export interface DishCommit {
  set: Partial<DishRow> & {
    took_ms?: number;
    error?: RunError | null;
  };
  spend?: number;
  breakdown?: BreakdownWrite;
  /** Set on the run while it is still going through its recipes. */
  run?: Partial<RunRow>;
}

/** The run's money, read fresh before a recipe is paid for. */
export interface RunMoney {
  status: RunStatus;
  spent_usd: number;
  carried_usd: number;
  cap_usd: number;
}

/** The database seam: SQL in production (`store_sql.ts`), a map in tests. */
export interface FeastRunStore {
  /** Takes the run's lease (420 s) when it is free, counting the claim, and
   *  reads its state; null when another worker holds it or it is gone. */
  claim(runId: string, lease: string): Promise<RunState | null>;
  /** Writes [commit] if the lease is still this step's; false if not. */
  commit(state: RunState, lease: string, commit: RunCommit): Promise<boolean>;
  /** Gives the lease back with nothing written. `retryInMs` holds it that
   *  long instead, so the watchdog tries again once it lapses; `counted`
   *  leaves the claim counted against the run. `error` is the failure the
   *  run stops with if its tries run out. */
  release(
    runId: string,
    lease: string,
    opts: { counted: boolean; retryInMs?: number; error?: RunError },
  ): Promise<void>;
  /** The household's cached breakdowns among [keys], by key. */
  cached(
    familyId: string,
    keys: string[],
  ): Promise<Map<string, Record<string, unknown>>>;
  /** Leases up to [parallel] recipes of a run at once, counting each live
   *  lease already out: the waiting ones first, by place, then any whose
   *  worker died. */
  claimDishes(
    runId: string,
    lease: string,
    parallel: number,
  ): Promise<DishRow[]>;
  money(runId: string): Promise<RunMoney | null>;
  commitDish(
    runId: string,
    dishId: string,
    lease: string,
    commit: DishCommit,
  ): Promise<boolean>;
  /** Gives a recipe's lease back: to `waiting` at once, or held
   *  `retryInMs` for the watchdog. */
  releaseDish(
    dishId: string,
    lease: string,
    opts: { retryInMs?: number },
  ): Promise<void>;
  /** Ends [leases] now, so the watchdog retries their steps within the
   *  minute: the worker is shutting down. */
  endLeases(leases: string[]): Promise<void>;
}
