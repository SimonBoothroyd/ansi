# `feast-plan` — the feast planner on the server

Plans a feast a step at a time, so the phone that asked can be locked, put away
or switched off
([the Feast plan](../../../docs/exec-plans/active/0070-feast.md), _Slice 9_). A
phone starts a run through `feast_plan_start`, reads it through `feast_planning`
and replies through `feast_plan_reply` (migration
`0071_feast_planning_online.sql`); this door does the rest. The plan it saves is
the feast's `feast_plan` row, which every phone already reads.

## How a run moves

```
a committed change to a run ─trigger─▶ feast_kick(run_id) ─pg_net─▶ POST {run_id}
                                                                      │ 202 at once
                                     EdgeRuntime.waitUntil: ONE step ◀┘
                       commit (the answer and its spend together) ─trigger─▶ the next kick
pg_cron, every minute: feast_run_watch() kicks a step whose lease lapsed
```

A step (`step.ts`, `feastPlanStep`) is at most one model call:

- **a recipe**: the cache (`feast_breakdown`) looked up by the key the bundle
  computes, a breakdown on a miss, checked with the bundle's
  `feastBreakdownProblems`, cached and its spend added. Three at once.
- **the start** (no call): the setup and the first turn, code's draft in it as
  check `c1`, by the bundle's `feastBegin`.
- **a turn**: one collation call, then its tools in the same commit:
  `check_plan` and `submit_plan` by the bundle's checker
  (`{check, ok,
  violations, clashes}`, the cook's clashes gathered into
  stretches of the day), `ask_cook` by pausing the run at `asking` with its
  question (its stretch, `when`, and each option's `lines`). A passing submit
  writes the feast's plan and ends the run `ready`. An answer keeps its
  question's `when`, so a later question's sheet can show what is settled.
- **a reply** (no call): the first fitting `feast_run_reply` applied (`answer`,
  `keep_planning`, `use_as_is`, `stop`, `allow_more`, `try_again`), the rest
  marked applied.

Every step re-reads the run first: deleted, replaced, past its day, at the
round's 15 turns or at its cap, it ends without a call. A paid answer is stored
with its spend before anything acts on it (a breakdown by its key, a turn at its
sequence number in `feast_run_message`), and a retried step uses the stored one.
A lease is 420 s, longer than a worker lives; a busy or failed step is released
with a 60 s hold, and a fourth try stops the run with _Couldn't reach Claude._
`feastPlanStep` never throws.

## Code drafts, the model patches

The model never writes a whole plan.

- **Code writes the first draft**
  (`app/lib/features/feast/domain/
  feast_plan_draft.dart`, in the bundle as
  `ansiFeastDraft`): every breakdown task under its own id, a recipe timer at
  its low end and any other task at its range's high end, each task ending as
  late as what waits on it allows and what nothing waits on ending at serving,
  dry prep moved before the first heat across as many lanes as there are cooks,
  each oven task at its recipe's figure, and shelves and rings first free. It
  settles no clash and groups no prep. `begin`'s first turn carries it, checked,
  as `draft: {check: "c1", plan, ok, violations, clashes}`; it is the run's
  `best_plan` until a check replaces it.
- **`check_plan` takes a patch** against an earlier check:
  `{base, upsert,
  remove}`, `upsert` whole tasks (one whose id is in the base
  replaces it where it stands, a new one goes at the end), `remove` task ids.
  The server applies it and checks the whole result, the next check, `c2`, `c3`,
  … through the whole run, every round. `{plan}`, a whole plan, is still read.
- **`submit_plan` takes `{check}`** (or `{plan}`): that plan is checked again
  and kept only if it passes.
- **Each `ask_cook` option names its plan's `check`.** The question is refused,
  as an ordinary tool error, while an option with lines names no check, or names
  one that did not pass or was never run; the model fixes the plan, checks it,
  then asks. The sheet never sees the check. The answer to a picked option is
  `{answer, check}`, so the model submits or patches from it.
- **Nothing is stored for it.** Each step rebuilds the checks from the
  conversation (`_shared/feast_checks.ts`): the first turn's draft as `c1`, then
  each `check_plan` input in order, so the same conversation gives the same ids.
  A bad base, an unknown task id or a malformed patch is a tool error the model
  corrects, never the run's end, and takes no id.

The eval runner (`evals/runner/feast_run.ts`) builds its first turn with the
same bundle and reads the tools through the same module, rebuilt from its
`draft.json` and transcript.

## The money

The household's own key pays, through `openFamilyDoor` and the same key doors
and KEKs as every Claude function; a key failure stops the run with the shared
words. Each call is priced from its billed usage at Opus 5.5's rates ($4 in, $20
out, $0.20 cache read, $5 cache write, per million) into
`spent_usd`. A run carries what earlier runs of the feast cost since its
last plan was kept (`carried_usd`), and refuses to start a call at or past
`cap_usd` ($5, raised $5 by each _Allow another $5_), stopping `capped`.

## The checker

`feast_domain.js` is the app's Dart (`app/lib/features/feast/server/`) compiled
to JS at `-O2`; `domain.ts` loads it and wraps its five calls (the checker, a
breakdown's problems, its key, the draft and the start). `make feast-bundle`
(`scripts/feast_bundle.sh`) rebuilds it and the parity corpus
`testdata/parity.jsonl` (the repo's fixtures and their mutants, answered by the
Dart VM), then runs the bundle over every line in Deno. Both files are committed
and excluded from `deno fmt` and `lint`; `app.yml` fails when either is stale.

## The contract

```
POST {run_id}      header x-feast-plan-secret: the shared secret
202 {run_id}       the step runs in the background
400 a run_id that is not a uuid · 401 no or wrong secret · 405 not a POST
500 the function is not wired (no secret or database URL)
```

## Seams

- `store_sql.ts`: the Postgres seam (`SUPABASE_DB_URL`, postgres.js, no prepared
  statements); jsonb goes in as text and is cast.
- `_shared/feast_run_notify.ts`: what a run tells the home (a question, the one
  reminder, planned, not quite there, stopped), sent through slice 8's
  `_shared/push.ts` to every device of the home; a cook's own stop sends
  nothing. Without the push secrets set, the sends count as failed and the run
  goes on.
- `scripted.ts`: `FEAST_PLAN_SCRIPT` names a JSON file of scripted breakdowns
  and turns that stands in for the model on a local stack. No deploy sets it,
  and it refuses to load where a KEK slot is set. The edge runtime reads only
  files bundled with the function: list the script under `static_files` in
  `[functions.feast-plan]` for the run
  (`static_files = ["./functions/feast-plan/<script>.json"]`), and name it as
  `./functions/feast-plan/<script>.json`.

## Deploying

`config.toml` has `[functions.feast-plan] verify_jwt = false`, and
`deploy-supabase.yml` deploys it with `--no-verify-jwt`. Before the first run,
on each stack:

- the function secret `FEAST_PLAN_SECRET`;
- the Vault secrets `feast_plan_url` (this function's URL) and
  `feast_plan_secret` (the same secret). Without them a kick does nothing, and
  runs wait at `queued`.

A local `supabase functions serve` needs the same secret in its env file, the
Vault values pointing at the served URL, and
`[edge_runtime] policy =
"per_worker"`, or each worker ends with its request.

## Tests

`step.test.ts` (the step machine over `fake_store.ts`, a fake model and a fake
clock: each step, idempotency, leases, the cap, replies applied once, a stale
answer, stopped and replaced runs, the turn cap, the key's failures, and the
Christmas fixture through the real checker drafted whole, patched twice, asked
by its checks and submitted by id), `_shared/feast_checks.test.ts` (a patch
applied and refused, the checks replayed), `index.test.ts` (the door),
`domain.test.ts` (the bundle over the fixtures), and `_shared/timeouts.test.ts`
(a step fits a worker; the lease outlives it). pgTAP:
`supabase/tests/feast_run.sql`.
