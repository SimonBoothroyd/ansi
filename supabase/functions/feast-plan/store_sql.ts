// The run store over Postgres (`SUPABASE_DB_URL`, service role): the SQL
// behind `run.ts`'s seam. Every write is held to the lease that claimed it,
// so a step whose lease lapsed (and was taken by another worker) writes
// nothing.

import type {
  BreakdownWrite,
  DishCommit,
  DishRow,
  FeastRunStore,
  MessageRow,
  PlanWrite,
  RunCommit,
  RunError,
  RunMoney,
  RunRow,
  RunState,
} from "./run.ts";
import { REPLACEABLE } from "./run.ts";

/** A query: text with `$n` parameters. One per transaction in [begin]. */
export type Query = <T = Record<string, unknown>>(
  text: string,
  params?: unknown[],
) => Promise<T[]>;

/** What the store runs its SQL on: a pool, and a transaction from it. */
export interface Sql {
  query: Query;
  begin<T>(fn: (tx: Query) => Promise<T>): Promise<T>;
}

/** The lease a step holds, in seconds (`FEAST_PLAN_LEASE_MS`). */
const LEASE_S = 420;

/** The columns of `feast_run` a commit may set, and their casts. */
const RUN_COLUMNS: Record<
  string,
  "jsonb" | "numeric" | "timestamptz" | "text" | "int"
> = {
  status: "text",
  round: "int",
  cap_usd: "numeric",
  carried_usd: "numeric",
  setup: "jsonb",
  question: "jsonb",
  answers: "jsonb",
  best_plan: "jsonb",
  best_violations: "jsonb",
  error: "jsonb",
  started_at: "timestamptz",
  planning_started_at: "timestamptz",
  finished_at: "timestamptz",
  asked_at: "timestamptz",
  reminded_at: "timestamptz",
};

const DISH_COLUMNS: Record<string, "jsonb" | "text" | "int"> = {
  status: "text",
  breakdown_key: "text",
  took_ms: "int",
  error: "jsonb",
  attempts: "int",
};

// JSON goes over the wire as text and is cast in SQL: the driver would
// otherwise encode a `jsonb` parameter a second time, into a JSON string.
function value(v: unknown, cast: string): unknown {
  if (v === null || v === undefined) return null;
  return cast === "jsonb" ? JSON.stringify(v) : v;
}

/** `col = $n::cast, …` for the columns of [set] that [columns] allows. */
function assignments(
  set: Record<string, unknown>,
  columns: Record<string, string>,
  params: unknown[],
): string[] {
  const out: string[] = [];
  for (const [col, v] of Object.entries(set)) {
    const cast = columns[col];
    if (!cast || v === undefined) continue;
    params.push(value(v, cast));
    out.push(
      `${col} = $${params.length}::${cast === "jsonb" ? "text::jsonb" : cast}`,
    );
  }
  return out;
}

const num = (v: unknown) => (v == null ? 0 : Number(v));
const isoOf = (v: unknown) =>
  v == null ? null : v instanceof Date ? v.toISOString() : String(v);

function runOf(r: Record<string, unknown>): RunRow {
  return {
    id: String(r.id),
    household_id: String(r.household_id),
    feast_id: String(r.feast_id),
    fingerprint: String(r.fingerprint),
    inputs: (r.inputs ?? {}) as Record<string, unknown>,
    requested_by: (r.requested_by as string | null) ?? null,
    requested_device: (r.requested_device as string | null) ?? null,
    status: r.status as RunRow["status"],
    round: num(r.round),
    turns: num(r.turns),
    spent_usd: num(r.spent_usd),
    carried_usd: num(r.carried_usd),
    cap_usd: num(r.cap_usd),
    setup: (r.setup as Record<string, unknown> | null) ?? null,
    question: (r.question as RunRow["question"]) ?? null,
    answers: (r.answers as RunRow["answers"]) ?? [],
    best_plan: (r.best_plan as Record<string, unknown> | null) ?? null,
    best_violations: (r.best_violations as RunRow["best_violations"]) ?? null,
    error: (r.error as RunError | null) ?? null,
    started_at: isoOf(r.started_at),
    planning_started_at: isoOf(r.planning_started_at),
    finished_at: isoOf(r.finished_at),
    asked_at: isoOf(r.asked_at),
    reminded_at: isoOf(r.reminded_at),
    attempts: num(r.attempts),
  };
}

function dishOf(r: Record<string, unknown>): DishRow {
  return {
    id: String(r.id),
    idx: num(r.idx),
    dish: String(r.dish),
    title: String(r.title),
    recipe_id: (r.recipe_id as string | null) ?? null,
    payload: (r.payload ?? {}) as Record<string, unknown>,
    breakdown_key: (r.breakdown_key as string | null) ?? null,
    status: r.status as DishRow["status"],
    spent_usd: num(r.spent_usd),
    attempts: num(r.attempts),
  };
}

async function writePlan(
  tx: Query,
  run: RunRow,
  plan: PlanWrite,
): Promise<void> {
  await tx(
    `insert into feast_plan (id, household_id, feast_id, plan, setup,
                             fingerprint, clashes, spent_usd, planned_at,
                             planned_by)
     values (extensions.uuid_generate_v5(extensions.uuid_ns_url(),
                                         'ansi:feast_plan:' || $1::uuid),
             $2, $1::uuid, $3::text::jsonb, $4::text::jsonb, $5, $6::text::jsonb,
             $7, now(), $8)
     on conflict (id) do update
        set plan = excluded.plan, setup = excluded.setup,
            fingerprint = excluded.fingerprint, clashes = excluded.clashes,
            spent_usd = excluded.spent_usd, planned_at = excluded.planned_at,
            planned_by = excluded.planned_by, planning_member_id = null,
            planning_device = null, planning_started_at = null,
            deleted_at = null, updated_at = now()`,
    [
      run.feast_id,
      run.household_id,
      JSON.stringify(plan.plan),
      JSON.stringify(plan.setup),
      plan.fingerprint,
      plan.clashes == null ? null : JSON.stringify(plan.clashes),
      plan.spentUsd,
      plan.plannedBy,
    ],
  );
}

/** The old builds' *being planned on Ada's phone* marker. A run nobody
 *  asked for by name sets none: the marker needs a member. */
async function writeMarker(
  tx: Query,
  run: RunRow,
  marker: "set" | "clear",
): Promise<void> {
  if (marker === "clear") {
    await tx(
      `update feast_plan
          set planning_member_id = null, planning_device = null,
              planning_started_at = null, updated_at = now()
        where feast_id = $1 and planning_member_id is not null`,
      [run.feast_id],
    );
    return;
  }
  if (!run.requested_by) return;
  await tx(
    `insert into feast_plan (id, household_id, feast_id, planning_member_id,
                             planning_device, planning_started_at)
     values (extensions.uuid_generate_v5(extensions.uuid_ns_url(),
                                         'ansi:feast_plan:' || $1::uuid),
             $2, $1::uuid, $3, $4, now())
     on conflict (id) do update
        set planning_member_id = excluded.planning_member_id,
            planning_device = excluded.planning_device,
            planning_started_at = excluded.planning_started_at,
            updated_at = now()`,
    [
      run.feast_id,
      run.household_id,
      run.requested_by,
      run.requested_device ?? "",
    ],
  );
}

async function writeBreakdown(
  tx: Query,
  familyId: string,
  b: BreakdownWrite,
): Promise<void> {
  // The app's own row id for the key, so a phone and the server that miss
  // one recipe at once write one row.
  await tx(
    `insert into feast_breakdown (id, household_id, key, recipe_id, servings,
                                  schema_version, model, breakdown)
     values (extensions.uuid_generate_v5(
               extensions.uuid_ns_url(),
               'ansi:feast_breakdown:' || $1::uuid || ':' || $2::text),
             $1::uuid, $2::text, $3, $4, $5, $6, $7::text::jsonb)
     on conflict (id) do nothing`,
    [
      familyId,
      b.key,
      b.recipeId,
      b.servings,
      b.schemaVersion,
      b.model,
      JSON.stringify(b.breakdown),
    ],
  );
}

export function sqlFeastRunStore(sql: Sql): FeastRunStore {
  const q = sql.query;
  return {
    async claim(runId, lease) {
      const [row] = await q(
        `update feast_run
            set lease_id = $2, lease_until = now() + make_interval(secs => $3),
                attempts = attempts + 1
          where id = $1 and deleted_at is null
            and (lease_until is null or lease_until < now())
          returning *`,
        [runId, lease, LEASE_S],
      );
      if (!row) return null;
      const run = runOf(row);
      const [context] = await q<{
        family_id: string | null;
        name: string | null;
        day: string | null;
        feast_deleted: boolean | null;
        prior_spent: unknown;
        prior_cap: unknown;
      }>(
        `select h.cookbook_id as family_id, f.name,
                to_char(w.week_start_date + f.day_of_week, 'YYYY-MM-DD') as day,
                f.deleted_at is not null as feast_deleted,
                (select coalesce(sum(o.spent_usd), 0) from feast_run o
                  where o.feast_id = r.feast_id and o.id <> r.id
                    and o.created_at <= r.created_at
                    and o.created_at > coalesce(
                      (select max(p.created_at) from feast_run p
                        where p.feast_id = r.feast_id
                          and p.status in ('ready', 'kept')
                          and p.created_at <= r.created_at), '-infinity'))
                  as prior_spent,
                (select o.cap_usd from feast_run o
                  where o.feast_id = r.feast_id and o.id <> r.id
                    and o.created_at <= r.created_at
                    and o.created_at > coalesce(
                      (select max(p.created_at) from feast_run p
                        where p.feast_id = r.feast_id
                          and p.status in ('ready', 'kept')
                          and p.created_at <= r.created_at), '-infinity')
                  order by o.created_at desc limit 1) as prior_cap
           from feast_run r
           join household h on h.id = r.household_id
           left join feast f on f.id = r.feast_id
           left join week_plan w on w.id = f.week_plan_id
          where r.id = $1`,
        [runId],
      );
      const dishes = await q(
        `select * from feast_run_dish
          where run_id = $1 and deleted_at is null order by idx`,
        [runId],
      );
      const messages = await q<MessageRow>(
        `select seq, role, content, usage from feast_run_message
          where run_id = $1 order by seq`,
        [runId],
      );
      const replies = await q(
        `select id, kind, tool_use_id, round, answer, member_id
           from feast_run_reply
          where run_id = $1 and applied_at is null and deleted_at is null
          order by created_at, id`,
        [runId],
      );
      const state: RunState = {
        run,
        familyId: context?.family_id ?? run.household_id,
        feast: context?.name == null || context.day == null ? null : {
          name: context.name,
          day: context.day,
          deleted: context.feast_deleted === true,
        },
        dishes: dishes.map(dishOf),
        messages: messages.map((m) => ({ ...m, seq: num(m.seq) })),
        replies: replies.map((r) => ({
          id: String(r.id),
          kind: r.kind as RunState["replies"][number]["kind"],
          tool_use_id: (r.tool_use_id as string | null) ?? null,
          round: r.round == null ? null : num(r.round),
          answer: (r.answer as string | null) ?? null,
          member_id: (r.member_id as string | null) ?? null,
        })),
        priorSpent: num(context?.prior_spent),
        priorCap: context?.prior_cap == null ? null : num(context.prior_cap),
      };
      return state;
    },

    commit(state, lease, commit: RunCommit) {
      const { run } = state;
      return sql.begin(async (tx) => {
        const params: unknown[] = [run.id, lease];
        const set = assignments(commit.set, RUN_COLUMNS, params);
        params.push(commit.spend ?? 0);
        set.push(`spent_usd = spent_usd + $${params.length}::numeric`);
        params.push(commit.turns ?? 0);
        set.push(`turns = turns + $${params.length}::int`);
        if (commit.progress) {
          set.push("step = step + 1", "attempts = 0");
          if (!("error" in commit.set)) set.push("error = null");
        } else {
          set.push("attempts = greatest(attempts - 1, 0)");
        }
        const [moved] = await tx(
          `update feast_run
              set ${set.join(", ")}, lease_id = null, lease_until = null,
                  updated_at = now()
            where id = $1 and lease_id = $2
            returning id`,
          params,
        );
        if (!moved) return false;
        for (const m of commit.messages ?? []) {
          await tx(
            `insert into feast_run_message (run_id, seq, role, content, usage)
             values ($1, $2, $3, $4::text::jsonb, $5::text::jsonb)
             on conflict (run_id, seq) do nothing`,
            [
              run.id,
              m.seq,
              m.role,
              JSON.stringify(m.content),
              m.usage == null ? null : JSON.stringify(m.usage),
            ],
          );
        }
        for (const d of commit.dishes ?? []) {
          const p: unknown[] = [d.id, run.id];
          const a = assignments(d.set, DISH_COLUMNS, p);
          if (a.length === 0) continue;
          await tx(
            `update feast_run_dish
                set ${a.join(", ")}, lease_id = null, lease_until = null,
                    updated_at = now()
              where id = $1 and run_id = $2`,
            p,
          );
        }
        if (commit.repliesApplied?.length) {
          await tx(
            `update feast_run_reply set applied_at = now()
              where run_id = $1 and id = any($2::uuid[])`,
            [run.id, commit.repliesApplied],
          );
        }
        if (commit.replaceOthers) {
          const [mine] = await tx<{ created_at: unknown }>(
            `select created_at from feast_run where id = $1`,
            [run.id],
          );
          await tx(
            `update feast_run
                set status = 'replaced', question = null,
                    finished_at = now(), updated_at = now()
              where feast_id = $1 and id <> $2 and deleted_at is null
                and created_at <= $3 and status = any($4::text[])`,
            [run.feast_id, run.id, mine.created_at, REPLACEABLE],
          );
        }
        if (commit.plan) await writePlan(tx, run, commit.plan);
        else if (commit.marker) await writeMarker(tx, run, commit.marker);
        return true;
      });
    },

    async release(runId, lease, opts) {
      await q(
        `update feast_run
            set lease_id = null,
                lease_until = case when $3::int > 0
                  then now() + make_interval(secs => $3::int / 1000.0)
                  else null end,
                attempts = case when $4 then attempts
                  else greatest(attempts - 1, 0) end,
                error = coalesce($5::text::jsonb, error),
                updated_at = now()
          where id = $1 and lease_id = $2`,
        [
          runId,
          lease,
          opts.retryInMs ?? 0,
          opts.counted,
          opts.error == null ? null : JSON.stringify(opts.error),
        ],
      );
    },

    async cached(familyId, keys) {
      const out = new Map<string, Record<string, unknown>>();
      const wanted = keys.filter((k) => /^[0-9a-f]{64}$/.test(k));
      if (wanted.length === 0) return out;
      const rows = await q<{ key: string; breakdown: Record<string, unknown> }>(
        `select key, breakdown from feast_breakdown
          where household_id = $1 and key = any($2::text[])
            and deleted_at is null`,
        [familyId, wanted],
      );
      for (const r of rows) out.set(r.key, r.breakdown);
      return out;
    },

    async claimDishes(runId, lease, parallel) {
      const rows = await q(
        `with going as (
           select count(*)::int as n from feast_run_dish
            where run_id = $1 and status = 'going' and lease_until >= now()
         ), next as (
           select id from feast_run_dish
            where run_id = $1 and deleted_at is null
              and status in ('waiting', 'going')
              and (lease_until is null or lease_until < now())
            order by idx
            limit greatest(0, $3::int - (select n from going))
            for update skip locked
         )
         ), claimed as (
           update feast_run_dish d
              set status = 'going', lease_id = $2,
                  lease_until = now() + make_interval(secs => $4),
                  attempts = d.attempts + 1, updated_at = now()
             from next
            where d.id = next.id
            returning d.*
         ), rang as (
           -- The run's row rings the planning screens: a dish taken.
           update feast_run set updated_at = now()
            where id = $1 and exists (select 1 from claimed)
            returning id
         )
         select * from claimed`,
        [runId, lease, parallel, LEASE_S],
      );
      return rows.map(dishOf).sort((a, b) => a.idx - b.idx);
    },

    async money(runId) {
      const [row] = await q(
        `select status, spent_usd, carried_usd, cap_usd from feast_run
          where id = $1 and deleted_at is null`,
        [runId],
      );
      if (!row) return null;
      return {
        status: row.status as RunMoney["status"],
        spent_usd: num(row.spent_usd),
        carried_usd: num(row.carried_usd),
        cap_usd: num(row.cap_usd),
      };
    },

    commitDish(runId, dishId, lease, commit: DishCommit) {
      return sql.begin(async (tx) => {
        const params: unknown[] = [dishId, lease];
        const set = assignments(commit.set, DISH_COLUMNS, params);
        params.push(commit.spend ?? 0);
        set.push(`spent_usd = spent_usd + $${params.length}::numeric`);
        const [moved] = await tx(
          `update feast_run_dish
              set ${set.join(", ")}, lease_id = null, lease_until = null,
                  updated_at = now()
            where id = $1 and lease_id = $2
            returning id`,
          params,
        );
        if (!moved) return false;
        const runParams: unknown[] = [runId, commit.spend ?? 0];
        const runSet = commit.run
          ? assignments(commit.run, RUN_COLUMNS, runParams)
          : [];
        const [run] = await tx(
          `update feast_run
              set spent_usd = spent_usd + $2::numeric, updated_at = now()
                  ${runSet.length ? `, ${runSet.join(", ")}` : ""}
            where id = $1
              ${runSet.length ? "and status = 'recipes'" : ""}
            returning *`,
          runParams,
        );
        if (!run && runSet.length) {
          // The run moved on meanwhile: the spend still counts.
          await tx(
            `update feast_run set spent_usd = spent_usd + $2::numeric,
                    updated_at = now() where id = $1`,
            [runId, commit.spend ?? 0],
          );
        }
        if (run && runSet.length) {
          await writeMarker(tx, runOf(run), "clear");
        }
        if (commit.breakdown) {
          const [family] = await tx<{ cookbook_id: string }>(
            `select h.cookbook_id from feast_run r
               join household h on h.id = r.household_id where r.id = $1`,
            [runId],
          );
          await writeBreakdown(tx, family.cookbook_id, commit.breakdown);
        }
        // A step that moved the run is told only if the run was still
        // going through its recipes.
        return runSet.length === 0 || run != null;
      });
    },

    async releaseDish(dishId, lease, opts) {
      await q(
        `update feast_run_dish
            set status = 'waiting', lease_id = null,
                lease_until = case when $3::int > 0
                  then now() + make_interval(secs => $3::int / 1000.0)
                  else null end,
                attempts = case when $3::int > 0 then attempts
                  else greatest(attempts - 1, 0) end,
                updated_at = now()
          where id = $1 and lease_id = $2`,
        [dishId, lease, opts.retryInMs ?? 0],
      );
    },

    async endLeases(leases) {
      if (leases.length === 0) return;
      await q(
        `update feast_run set lease_until = now() - interval '1 second'
          where lease_id = any($1::uuid[])`,
        [leases],
      );
      await q(
        `update feast_run_dish set lease_until = now() - interval '1 second'
          where lease_id = any($1::uuid[])`,
        [leases],
      );
    },
  };
}
