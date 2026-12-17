# Exec plan: Feast planning talks to the server, not to its local copy

- **Status:** shipped as `v0.47.0` (2026-12-17) — drawn in `feast.html`; every question ruled (see *Rulings*). Not yet seen on a real phone
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after the first real use of `v0.46.0`)
- **Created:** 2026-12-17
- **Shipped as:** `v0.47.0`

## Goal

A feast's planning run lives on the server, and the phone asks the server
about it directly. Opening the planning screen, from a push, a refresh or a
link, shows the run the server has: it never starts one because this
phone's synced copy has not caught up, never says a feast is gone because a
row is missing here, and never replaces a run another phone (or this one)
is waiting on. While a run is going, the server refuses any change to what
it is planning from. The screen hears of changes live, and says so whenever
it has lost Ansi. Every word a cook sends says *sending*, *sent* or
*couldn't send*. PowerSync keeps carrying the kept plan, the ticks, the
nudges and the Week's badge, so cooking on the day stays offline.

Plan [0070](./0070-feast.md) (slice 9) built the server half: the
`feast-plan` step machine, its triggers, the watchdog and the cap. This plan
changes how a device starts, reads and answers a run, and the server rules
that let a start replace a run under way and an edit change a feast mid-run.
It is its own plan because 0070 is already the record of nine slices;
0070's slice 9 points here for the device side.

## What went wrong

The first real use, on the web app on an Android phone over a patchy
mobile signal:

1. Claude asked a question and the push arrived. The tap cold-opened
   `/feasts/<id>/planning`; the run had not synced down yet, so
   `FeastPlanningController._open` → `_wantsNewRun` saw no run and inserted
   a new one, and the server's start (`replaceOthers` in
   `feast-plan/store_sql.ts`) marked the live, asking run `replaced`. The
   $0.57 it had spent still counted against the feast's cap, and bought
   nothing.
2. A refresh showed no question: the new run was `asking` on the server, the
   local copy was behind.
3. Another refresh said *This feast isn't on the Week any more*:
   `FeastPlanner.open` read the feast from the local database, found no row
   yet, and returned `FeastOpenGone`.

All three are one mistake: **an absent local row was read as a fact about
the server.** v0.46.0 started a run by inserting rows into its local copy,
read the run from its local copy, and answered by queueing a row. A
download that had not arrived looked exactly like *nothing under way*, *no
plan* or *no feast*.

## Rulings

The owner's answers to this plan's questions:

1. **Updates:** Realtime as the doorbell, with a slow safety read; and an
   indication whenever there is no connection to the server.
2. **Starts:** only a *Plan* tap starts a run; a push, a refresh, a link or
   the back button only read. *"This should be server enforced idempotent so
   we don't trigger multiple planning accidentally."*
3. **A feast edited while it is planned:** *"the server rejects the edit."*
   There is no run planning from inputs that changed under it.
4. **v0.46.0 phones:** no rollout handling (*"I'm the only one awake, leave
   this for now"*). A v0.46.0 phone must update before it plans a feast.
5. **The network dropping mid-run:** the last state stays, greyed, under
   *Offline · as of 01:44*, and nothing can be sent until it is back.
6. **Android's ask:** the system's own dialog, straight after sign-in;
   Android's exact-alarm page stays on the first timer.
7. **Recipe and week-line edits while a feast plans:** not refused. The
   run plans from its own copy of every dish (`feast_run_dish.payload`);
   once planned, a recipe changed meanwhile shows the existing amber *plan
   again* on the Week row and the timeline.
8. **The feast form's save is a submit the server answers** (*"on save is
   more like form submit that gets validated server side"*): only the feast
   form. Nothing changes on the device until the server says yes; a refusal
   or no answer leaves the form open with the edits in it and says why
   under the button. The form does not save offline.
9. **The kitchen and the Week stay like the rest of the app** (*"I want
   kitchen and week to stay as similar in code as the rest of the app"*):
   they write through sync as everything else does, with no planning lock.
   The edit guard is the backstop; the rare refused change shows as the
   *wasn't saved* banner.
10. **A failed answer** keeps the question sheet open and the answer
    chosen, says *Couldn't reach Ansi. Your answer is still here.*, and
    *Send* sends it again. *Later* goes back to the Week.

## The rule

- **The server is the only truth for a planning run.** A device starts,
  reads and answers a run by calling the server, online. What the device has
  synced about a run is a hint, used for two things only: the Week row's
  *planning* and *a question* badge, and the feast form's lock (see *The
  feast form*).
- **The server, not the app, guarantees at most one going run per feast**
  (`queued`, `recipes`, `planning` or `asking`), whatever the devices send:
  a double tap, two phones at once, a retry after a lost response, an old
  build. A device cannot insert a run at all; the one way in is
  `feast_plan_start`, which locks the feast's row, returns the run already
  going instead of making another, and replaces a run only for a *Start
  over* that names it. A partial unique index makes a second going run
  impossible even for a bug in that function.
- **While a run is going, the server refuses any change to what it plans
  from** (*The edit guard*). The feast form asks the server and shows its
  answer; every other write is refused on upload. The server is what
  holds.
- **Nothing is concluded from a missing local row.** A missing feast, plan,
  kitchen or recipe on this device means *not here yet* until either the
  server says otherwise or this device has caught up (see *Caught up*). The
  words for it are *Catching up*, never *gone*, *not planned* or *nothing
  under way*.
- **Starting is a tap, and the server decides.** A run starts only from a
  *Plan* tap, carried to the screen as an intent. Opening the screen any
  other way only reads. A tap only asks: the server answers with the run
  already going, the plan already kept, the run waiting on a choice, or a
  new run.

### Caught up

Some decisions still need this device's own rows: building a run's inputs
(the recipes, the week's line edits, the kitchen) and its fingerprint. Those
wait until the device is **caught up**: PowerSync is connected, not
downloading, and has a checkpoint since it connected (`SyncStatus.connected
&& !downloading && hasSynced`, read once and then live). A *Plan* tap made
before that shows *Catching up with your recipes…* and goes once it is.
Offline, it says it cannot plan offline, as every Claude door does. A
missing kitchen asks for the kitchen, and a missing recipe says *isn't in
the Library any more*, only when caught up.

## The server (migration `0071_feast_planning_online.sql`)

Three Postgres functions, called with `supabase.rpc` as the signed-in cook
(PostgREST, the same JWT PowerSync uses), not edge functions: each is one
short transaction, has no cold start, and can lock the feast's row so two
phones tapping at once are served in turn. The run's steps are kicked
exactly as today, by 0069's triggers on the rows these functions write.

### `feast_planning(p_feast uuid, p_with_plan boolean default false) → jsonb`

The read. `security invoker`, `stable`: RLS (`my_home_ids()`) and 0069's
column grants apply as they do to sync, so it shows nothing PowerSync would
not.

```
{ now,                          -- the server's clock: every timer on the
                                --   screen counts from it, not the phone's
  feast: { id, name, day, eat_at, deleted } | null,   -- null: not in your homes
  plan:  { fingerprint, has_plan, spent_usd, clashes, planned_at,
           planned_by, plan?, setup? } | null,        -- plan/setup only with p_with_plan
  run:   { id, status, fingerprint, round, turns, spent_usd, carried_usd,
           cap_usd, question, answers, best_violations, error,
           requested_by, requested_device, started_at, planning_started_at,
           asked_at, finished_at, created_at,
           has_best_go,
           dishes: [{ idx, title, status, took_ms }] } | null }
```

`run` is the feast's newest run that is not `replaced`. `feast: null` and
`deleted: true` are the only ways the screen may say the feast is gone.

### `feast_plan_start(p_feast, p_run, p_mode, p_fingerprint, p_inputs, p_dishes, p_replace, p_device) → jsonb`

The start, idempotent. `security definer`, `search_path` pinned; checks the
feast is in `my_home_ids()` and locks its row (`for update`), so concurrent
calls for one feast run one at a time.

- `p_run` is a UUID the device makes once per tap, so a call retried after a
  lost response finds its own run (`started`, same id) instead of making a
  second. A second tap, or another phone, makes its own id, finds the run
  going, and is answered with it (`going`).
- `p_mode`:
  - `plan` (the Week title of a feast with no plan, the timeline's *Plan the
    feast*, *Not planned yet*'s button): starts only when nothing is going,
    no plan is kept at all, and no run of this fingerprint is waiting on a
    choice.
  - `plan_again` (the form's *Plan the feast* after an edit, *plan again* on
    the row or the timeline): as `plan`, but a kept plan from other inputs
    does not stop it.
  - `start_over` (the button of that name): replaces `p_replace`, the run
    the cook was looking at, if it is still the newest. If someone else
    started over first, the answer is their run.
- `p_inputs`, `p_dishes`: what 0069's insert grants took (the inputs, each
  dish's `dish`, `title`, `recipe_id` and `payload`), checked for shape and
  size here (1–40 dishes, `inputs.dishes` equal to their count).
  `requested_by` is the caller's member row in the feast's home, found here,
  never taken from the device. The run's `created_at` is `clock_timestamp()`,
  so two runs made in one transaction still order.

| Answer | When | The screen |
|---|---|---|
| `{outcome: "started", run_id}` | a new run was made (or this `p_run` was made before) | follows the run |
| `{outcome: "going", run_id}` | a run is going; nothing new was made | follows it |
| `{outcome: "planned"}` | `plan`/`plan_again` found a kept plan it must not replace | *Ready* |
| `{outcome: "waiting", run_id}` | the newest run of this fingerprint waits on a choice (*Not quite there*, the cap, a failure) | that run's choices |
| `{outcome: "past"}` | the feast's day has passed everywhere | the timeline |
| `{outcome: "gone"}` | no such feast in your homes, or deleted | *This feast isn't on the Week any more* |

Errors (raised): `22023` *unreadable* (bad mode, shape or size), `42501`
(not signed in). A network failure is the device's; the device retries
with the same `p_run`.

### `feast_plan_reply(p_run, p_reply, p_kind, p_tool_use_id, p_answer, p_round, p_device) → jsonb`

Every word a cook sends: an answer, *Stop planning*, *Keep planning*, *Use
it as it is*, *Allow another $5*, *Try again*. `security definer`; checks the
run is in `my_home_ids()`, locks the run's row, decides whether the reply
fits the run as it stands, and inserts it into `feast_run_reply` only if
it does. 0069's trigger kicks the step, which applies it as today. `p_reply`
is a UUID the device makes once per tap: a retry finds the reply and gets
the same answer.

| Answer | When |
|---|---|
| `{outcome: "sent"}` | the reply fits and is queued for the server's next step |
| `{outcome: "answered", by, answer}` | an answer to a question somebody else answered first (in `answers`, or an earlier reply not yet applied); `by` is their member id |
| `{outcome: "moved", status}` | the run is no longer where the cook saw it (stopped, replaced, ready, asking something else); nothing was sent |

**First answer wins** is decided here, at once, under the run's row lock;
the step still applies replies in order.

### One going run per feast

- `feast_plan_start` is the only door: **0071 revokes 0069's device
  `insert` grants** on `feast_run`, `feast_run_dish` and `feast_run_reply`
  (and their insert policies go). A v0.46.0 phone's *Plan* tap is then
  refused (`42501`) and shows as a change that didn't sync; it must update.
- **`feast_run_one_going`**, a partial unique index on `feast_run
  (feast_id) where deleted_at is null and status in ('queued', 'recipes',
  'planning', 'asking')`. 0011's doctrine against unique indexes is about
  tables devices insert into through sync; no device inserts here any more.
  Cloud has no feast with two going runs today (the deploy pre-reads it);
  the migration fails loudly if one appears, and nothing is changed to make
  it pass.
- **`feast-plan` never replaces a going run.** `REPLACEABLE` in
  `store_sql.ts` loses `queued`, `recipes`, `planning` and `asking`; the
  start's `replaceOthers` tidies only older runs that have ended. Replacing
  a going run is `feast_plan_start`'s, under the feast's lock, and only for
  `start_over`.

### `feast_save(p_feast, p_household, p_week_start, p_day, p_draft jsonb) → jsonb`

The feast form's save: the feast's row and its dishes in one transaction,
`security invoker`, so RLS and the edit guard apply as to any cook's write.
`p_draft` is the form (`name`, `meal_slot`, `eat_at`, `eaters`, `guests`,
`cooks`, `servings`, `scale_to_recipe_id`, `dishes` as recipe ids, one to
forty). A new `p_feast` makes the feast on the home's week for
`p_week_start` (making the week if it has none); one already there is
locked and saved over, its day kept. Each wanted recipe keeps one live meal
of the feast (a dish on twice is two meals), a new one is added at the
day's end, and the rest are taken off. The same save sent twice makes one
feast. It answers `{feast_id, updated_at}`, or refuses:

| Code | When | The form says |
|---|---|---|
| `23514` `feast_planning_under_way` | Claude is planning it and the save touches what it plans from | *Claude is planning this feast, so it wasn't saved. Your edits are still here.*, and locks with *Stop planning* |
| `P0002` | the feast was taken off the Week | *This feast isn't on the Week any more.* |
| `22023` | a draft it cannot read | *Ansi couldn't save this. Your edits are still here.* |
| `42501` | not signed in, or not the caller's home | the same |
| no answer in 10 s, or no network | — | *Couldn't reach Ansi. Your edits are still here.* |

Before it calls, the form waits, up to 10 s, for this device's own queued
writes to upload (a recipe made a moment ago must be on the server before
a feast can name it); offline, it stops waiting at once and says *Couldn't
reach Ansi*, and past 10 s it calls anyway. After a yes it waits, up to
10 s, for the saved row to come down, so the Week and planning read the
saved feast, then closes.

### The edit guard

While a feast has a going run, the server refuses a change to anything the
run is planning from. The inputs, by table:

| Table | Refused while planning | Still allowed |
|---|---|---|
| `feast` | `eat_at`, `cooks`, `eaters`, `guests`, `scale_to_recipe_id` (the servings), `week_plan_id` and `day_of_week` (the day), `deleted_at` (taking it off the Week) | `name`, `meal_slot`, `updated_at` |
| `plan_entry` (a feast's dishes) | an insert with this `feast_id` (a dish added); an update of `recipe_id`, `feast_id` (moved in or out) or `deleted_at` (a dish removed); a delete | anything else on the row |
| `household` | `kitchen`, while any feast of that home is planning | everything else |

Taking a planning feast off the Week is refused rather than stopping the
run, so the cook stops planning on purpose first. Not refused: recipe edits
and the week's line edits, which the run already holds as its snapshot
(`feast_run_dish.payload`); a recipe changed meanwhile shows *plan again*
once the plan is kept (ruling 7).

**How.** A `before insert or update or delete` trigger on each of the three
tables, `security definer`, `search_path` pinned. `feast_save` meets the
same triggers. It compares the guarded
columns only (an upload's `PATCH` carries only what changed, and an `upsert`
that changes nothing guarded passes), takes the feast's row lock (`for
share`), so it is served in turn with `feast_plan_start`, and if a run is
going raises **`23514` with the constraint name
`feast_planning_under_way`** and the message *Claude is planning this feast*.
It is a trigger because PowerSync's upload writes the dishes, the
kitchen and a removed feast: plain PostgREST writes, one per queued change. A writer acting for
the server (`service_role`, e.g. the watchdog) is not guarded.

**A synced edit that reaches the server mid-run** (the Week's `−`, a
dish's line, the kitchen). The connector
already treats every `23xxx` as fatal (`isFatalPostgrestError`): it drops
that crud transaction, so the queue never sticks, and reports the drop
(`DroppedWriteSink`). PowerSync then puts the server's rows back on the
phone at the next checkpoint, so the edit is undone here too (the build
proves this on the real-schema harness). Ops of the same transaction that
went up before the refused one stay (a renamed feast keeps its name); the
guarded change and everything after it do not. What the cook sees, in place
of the generic *didn't sync* line (*It's only on this phone*, which would be
untrue here):

> **Your change to Christmas dinner wasn't saved.** Claude was planning it,
> so it's back as it was. Stop planning first, then change it again.
> *Open it*

`DroppedWrite` recognises the reason from the code and constraint;
`dropped_write_subject.dart` names the feast; the banner and the *Didn't
sync* sheet use the words above, and *Open it* opens the feast's planning
screen.

### Realtime (the doorbell)

- 0071 adds `feast_run` to the `supabase_realtime` publication. The device
  subscribes to `postgres_changes` on `feast_run` filtered by `feast_id`.
  **The channel's authorisation is the table's own RLS**: Realtime checks
  `feast_run_read` (`my_home_ids()`) for each change and each subscriber,
  with the subscriber's JWT, so a device hears only its homes' runs. The
  payload is ignored: an event only means *read again*. pgTAP and the build
  check that an event carries no column the cook cannot select (`inputs`,
  the lease); if Realtime ever did, the doorbell becomes a `realtime.send`
  Broadcast from 0069's step trigger on a private channel `feast:<id>`,
  authorised by a policy on `realtime.messages`, with an empty payload.
- Every committed step, every claim and every dish settled updates the
  `feast_run` row (its lease, `step`, `updated_at`), so the doorbell rings
  for dish progress too.

### How the screen stays current

- **A read** (`feast_planning`) on open; on every `SUBSCRIBED` status of the
  channel, which is the first join **and every rejoin after the socket
  reconnects** (Realtime does not replay what a dropped socket missed, so
  the rejoin's read is what catches up); on each doorbell (coalesced to one
  read in flight, and one queued behind it); on resume
  (`AppLifecycleState.resumed`, which Flutter web raises from
  `visibilitychange`); and when the network returns.
- **A safety read every 20 s** while the run is going or asking, whatever
  the channel says. It covers a socket that died without saying so (a
  heartbeat can take half a minute to notice). None once the run has ended.
- After a failed read: again at 2, 4 and 8 s, then every 15 s, with *Try
  now*.
- supabase_flutter rejoins the channel by itself (1, 2, 5, 10 s), and hands
  it each refreshed token. A browser throttles a hidden tab and Android may
  kill its socket; resume reads at once and the client rejoins.

### The connection indicator

Wherever a live server read is on screen (the planning screen in every state
but *Catching up*; the timeline's *Fetching your plan…* and *Being planned*;
the feast form's planning check), and only there, a strip sits under the
header. It shows **after 3 s** without a connection, so an ordinary rejoin
never flickers it, and goes the moment both are back.

| The device has | The strip | The screen |
|---|---|---|
| a live channel and a good last read | nothing | as is |
| a good last read under 30 s old, but no live channel | grey, *Reconnecting to Ansi · updated 01:44* | as is; taps still send (they are their own calls) |
| a failed last read | amber, *Offline · as of 01:44 · trying again* | greyed; nothing sends; *Stop planning* and the sheet are off until it is back |
| no read yet, and the first failed | no strip: the *Can't reach Ansi* card | — |

*01:44* is the last read that worked, in the device's own clock. The Week's
badge and the timeline's plan are PowerSync's, and keep the existing sync
banner (*Changes aren't reaching the other phone*), not this strip.

## The states the planning screen draws

| State | When | Says | Can do |
|---|---|---|---|
| **Catching up** | the first read has not answered (up to 10 s) | *Catching up with Ansi…* | Back |
| **Can't reach Ansi** | the first read failed; retrying | *Can't reach Ansi. Planning happens on Ansi's server, so nothing has been started or lost here. This page carries on when the phone is back online.* *Trying again in 8 s* | *Try now*, Back |
| **Reconnecting** | no live channel, a fresh read | the state, with the grey strip | as the state |
| **Offline, as of 01:44** | a later read failed | the last state this phone saw, greyed, under the amber strip | nothing that sends; Back |
| **Going through the recipes** | `queued`, `recipes` | as built | *Stop planning* |
| **Working out the timings** | `planning` | as built | *Stop planning* |
| **A question** | `asking` | the clash sheet, as built | answer, *Later*, *Stop planning* |
| **Sending** | a tap is with the server | the tapped option's arrow becomes a spinner, *Sending…*; the others dim | nothing else sends |
| **Couldn't send** | the call failed | the sheet stays open, the answer still chosen: *Couldn't reach Ansi. Your answer is still here.* | *Send*, same reply id |
| **Answered elsewhere** | `answered` | *Ada answered first: All at 200°. Claude is carrying on.* | — |
| **Ready** | `ready`, `kept`, or `planned` | as built, read with `p_with_plan` | *See the plan* |
| **Not quite there / the cap** | `not_quite`, `capped` | as built | as built |
| **Planning stopped** | `stopped` with no error | *Planning stopped. Ada stopped it at 01:52. Nothing more is spent.* *Spent so far: $0.57* | *Start over*, Back to the Week |
| **Couldn't plan** | `stopped` with an error | as built | *Try again*, *Copy details* |
| **Not planned** | `show` intent, nothing going, no plan | *Not planned yet.* | *Plan the feast* |
| **Gone** | `feast: null` or `deleted` | *This feast isn't on the Week any more.* | Back to the Week |
| **Past** | `past` | the timeline | — |

The clocks (*0:24*, *2:14*) count from the run's own times against the
read's `now`, so a phone with a wrong clock shows the same as the others.

## The feast form

The one door that asks the server first (ruling 8):

- **Saving** is `feast_save`, once this device's queued writes have gone
  up (10 s at most; offline, at once *Couldn't reach Ansi*). The button's
  spinner covers the wait and the call. A refusal or no answer is said
  under the button, the edits kept, and *Save* sends them again (a new
  feast keeps its id across tries). Nothing is written on the device.
- **While Claude plans** (what has synced says a run is going, or the
  server just refused a save for it), the form reads the server and opens
  read-only, with an amber callout at the top, *Claude is planning this
  feast. Stop planning to change it.*, and *Stop planning* (the reply, with
  its sending and couldn't-send states). The name and slot stay editable,
  and *Delete the feast* is greyed. Once the read says it has stopped, the
  form unlocks in place. The strip shows here too, since the form reads the
  server.

Every other write (the Week's `−`, the kitchen, a dish's line) goes
through sync as in the rest of the app, with no planning check (ruling 9).
The rare one the server refuses mid-run is the *wasn't saved* banner
above.

## The rest of Feast, swept

Every place that reads a missing local row, and what it does instead:

| Where | Before | Now |
|---|---|---|
| `FeastPlanner.open` (`domain/feast_planner.dart`) | no local feast → `FeastOpenGone` | the server's read decides gone; the local feast is needed only to build inputs, after *Caught up* |
| `FeastPlanner.open`, the kitchen | no local kitchen → the first-time kitchen sheet | asked only when caught up and still unset |
| `FeastPlanInputs.missing` | a recipe absent here → *isn't in the Library any more* | only when caught up |
| `FeastPlanningController._wantsNewRun` | no local run → start | deleted; starting is a tap's intent and the server's answer |
| `FeastPlanningController._follow` | no local plan → shows the run, or waits | *Ready* comes from the read (`p_with_plan`) |
| `FeastTimelineView` (`/feasts/:id`), no local feast | a blank page titled *Feast* | *Catching up* while not caught up; then the server's read: gone, or *Catching up* while the rows arrive |
| `FeastTimelineView`, no local plan | *No plan yet.* + *Plan the feast* | the same read: a kept plan → *Fetching your plan…* until it syncs; a run going → *Being planned* with *Open planning*; nothing → *No plan yet.* + *Plan the feast* (`plan` intent); offline and not caught up → *Can't check for a plan offline* |
| The *Planned* push and every timer push (`feast_run_notify.ts`, `feast-ring`) | open `/feasts/<id>`, which then hit the row above | unchanged routes; the timeline's catching-up state does the rest |
| The question, *Not quite there* and *stopped* pushes | open `/feasts/<id>/planning`, which could start a run | the same route; with no intent it only reads |
| A push's **+1 min** (`addPushedFeastMinute`, `push_runner.dart`) | no local feast or plan → the press is silently dropped | waits for *Caught up* (up to 30 s) and the rows, then writes; if they never come, the notification says *Couldn't add a minute. Open the feast.* |
| A push's **Stop** (`stopPushedFeastTimer`) | writes the tick (fine offline) | unchanged |
| `FeastOnTheDay` (the day's timers and prompts) | waits for the local feast and plan | unchanged: it never concludes anything from a missing row |
| `FeastWeekRow` | no local feast → no row | unchanged: the Week is the local copy |
| `feastStanding` (the row's badge) | the local run's status | unchanged, a hint; a stale *planning* opens the screen, which reads the truth |
| `feastTitleRoute` | unplanned **or loading** → the planning route | unplanned → planning with `plan` intent; loading → planning with `show` intent; going → `show` |

**Where the line falls.** Online, through four functions: starting,
reading and answering a run, and saving the feast form. Refused by the server: edits to a planning
feast's inputs. Synced, through PowerSync: the feast, its dishes and the
form's result; the home's kitchen; the kept plan (`feast_plan`); ticks,
nudges and extra minutes; the breakdown cache; and the run's status for the
Week badge and the form's lock. Cooking on the day needs only the synced side.

## App changes, by file

Domain (pure Dart):

- `features/feast/domain/feast_run.dart` — `FeastRun` and `FeastRunDish`
  parse the read's JSON (`FeastRun.fromJson`) instead of local rows. New
  `FeastPlanningRead` (`now`, the feast or null, the plan summary, the run),
  `FeastStartOutcome` and `FeastReplyOutcome` (sealed, one class per answer
  above), and `FeastPlanIntent { show, plan, planAgain }`.
  `FeastRunRepository` becomes `read(feastId, {withPlan})`,
  `start(request, {mode, replace})`, `reply(runId, kind, {…})`, each taking
  the id it makes itself, and `changes(feastId)`, the doorbell as a stream
  of `ring` and `status(subscribed | lost)`.
- `features/feast/domain/feast_live_read.dart` (new) — when to read and
  what the strip says, as pure functions of the channel's status, the last
  read and its time, the failures in a row and the clock; tested to the
  second.
- `features/feast/domain/feast_planner.dart` — `open` no longer returns
  gone; inputs are built on demand, behind *Caught up*.

Data:

- `features/feast/data/feast_run_repository_impl.dart` — becomes
  `RemoteFeastRunRepository` over `SupabaseClient.rpc` (a 10 s deadline per
  call, a network failure mapped to `FeastUnreachable`) and
  `SupabaseClient.channel` for the doorbell. The local `watchLatest` shrinks
  to `watchBadge(feastId)` (status only) for `feastStanding` and the edit
  doors.
- `features/feast/data/feast_providers.dart` — the wiring, and
  `feastCaughtUpProvider` (from `PowerSyncDatabase.statusStream`), shared
  with the timeline and the push's *+1 min*.
- `core/sync/schema.dart` — `feast_run_dish` and `feast_run_reply` leave the
  local schema; `docker/powersync.yaml` and
  `docker/powersync-cloud.streams.yaml` stop syncing `feast_run_dish`.
  `connector.dart`'s `insertOnceTables` and `insertOnlyTables` lose their
  feast entries.
- `core/sync/dropped_write.dart`, `shared/dropped_write_subject.dart`,
  `shared/sync_banner.dart` — the *wasn't saved, Claude was planning it*
  reason, its words and its *Open it*.

Presentation:

- `feast_planning_controller.dart` — rewritten around the read and the
  doorbell: the states in the table, the strip, the intent from the route's
  `extra` (lost on a web refresh, which is what makes a refresh only read),
  the pending send (`sending`, `failed`) beside the state, and the last good
  read kept for *Offline, as of*.
- `feast_planning_view.dart` — the new states and the strip; *Planning
  stopped* drawn.
- `feast_question_sheet.dart` — a tapped option shows *Sending…*, then
  closes on `sent`; a failure keeps it chosen with *Couldn't reach Ansi.
  Your answer is still here.* and *Send*; *answered first* closes on
  `answered`. The typed answer's send works the same.
- `feast_timeline_view.dart` — *Catching up*, *Fetching your plan…*,
  *Being planned*, the honest *No plan yet*, and the strip on the two that
  read the server.
- `feast_form_sheet.dart` — the save through `FeastSaver`
  (`domain/feast_saver.dart`, `data/feast_saver_impl.dart`) and the lock
  while planning; `feast_week_row.dart` — the routes carry their intent
  (`plan`, `planAgain`, `show`).
- `shared/ansi_server_strip.dart` (new) — the strip, one widget for every
  screen above.
- `core/router/app_router.dart` — `/feasts/:id/planning` reads its intent
  from `extra`, defaulting to `show`.
- `features/push/presentation/push_runner.dart` — *+1 min* waits for
  *Caught up* (above).

### Notifications on Android, in the same release

- **Asked once on first launch after sign-in**, with the system's own
  dialog and nothing before it. `PushRunner`, when the session is ready on
  Android (not web), calls the timers' `askOnce()`, which already asks for
  notifications once per install and remembers it
  (`timers/data/local_timer_platform.dart`). Android's exact-alarm page
  stays on the first timer. The first feast timer then finds the question
  already asked and asks nothing.
- **Ring on this phone says when notifications are off.**
  `RingHereRow` (`push/presentation/ring_here.dart`) reads a new
  `notificationsAllowed()` on the push platform: Android's
  `areNotificationsEnabled()`, a browser's `Notification.permission`.
  When they are off, the switch is drawn off and greyed, and the line under
  it says *Notifications are off for Ansi in Android's settings, so nothing
  rings here.* with *Open settings* (a new `openNotificationSettings` on
  `PushBridge.kt`: `ACTION_APP_NOTIFICATION_SETTINGS`). In a browser that
  refused, it says *Notifications are blocked for this site in the browser's
  settings.* with no button. It is read again on resume.
- **Web asks only from a tap**, as now.

## Rollout

One order: **deploy-supabase first** (migration `0071`, `feast-plan` with
the `REPLACEABLE` change, the streams without `feast_run_dish`), **then the
release**. Before the deploy, a read-only query confirms no feast has two
going runs on cloud. A v0.46.0 phone must update before it plans a feast:
its starts, replies and dish progress stop working at the deploy, and its
attempts show as changes that didn't sync. `docs/cloud-setup.md` gains its
ledger entry when `0071` reaches cloud; `docs/release.md` §3d says `no
tour` for the release (nothing moves).

## Tests

- **pgTAP** (`supabase/tests/feast_planning_online.sql`): each start answer
  in the table; a retried `p_run` returns the same run; two starts with
  different ids, and two `start_over` calls naming the same run, make one
  new run; `start_over` naming a stale run replaces nothing; the partial
  index refuses a second going run inserted as `service_role`; a device
  cannot insert into `feast_run`, `feast_run_dish` or `feast_run_reply`;
  each reply answer, an answer after another's is `answered`, a retried
  `p_reply` returns the same; `feast_save` (`feast_save.sql`) makes a feast
  with its week and dishes, makes one when sent twice, keeps, adds and
  takes off dishes, and refuses an unreadable draft, a stranger, a feast
  taken off the Week and a planned-from change while a run goes (the name
  still saves); the edit guard refuses each guarded column of
  each table while a run goes (`23514`, `feast_planning_under_way`) and
  allows the name, the slot and every column once the run has ended; the
  read shows no other home's feast, no ungranted column (`inputs`, the
  lease) and never a `replaced` run; `feast_run` is in `supabase_realtime`;
  `feast_run_message` still unreadable. Rows in
  `rls_household_isolation.sql` for the three functions. Proved on an
  isolated stack (`ansiproof`, with Realtime on), never the shared one, and
  there a subscriber of another home hears nothing.
- **Deno** (`feast-plan/step.test.ts`, `store_sql`): a start never replaces
  a going run; `REPLACEABLE` holds no going status.
- **Dart, unit**: `feast_live_read.dart`'s reads and strip, to the second
  (a rejoin reads, a silent socket is caught by the 20 s read, the 3 s
  grace, *Reconnecting* versus *Offline*); `FeastRun.fromJson` over the
  read's JSON (the fixture is the spike's real output); the controller's
  states from a fake repository: the cold open with no local rows that
  reads `asking` shows the question and calls `start` zero times; a failed
  first read is *Can't reach Ansi*, not gone; a failed read later keeps the
  last state as *Offline*; `answered`, `moved`, a failed send and its retry
  with the same id; `show` never starts, whatever the read says. The
  connector and the banner on a `23514 feast_planning_under_way` drop: the
  queue moves on and the words are the feast's. `RemoteFeastRunRepository`
  and `RemoteFeastSaver` against a fake `rpc` and channel (the save sent
  only once the queue has gone up, sent anyway past the deadline, and
  refused at once offline; `feastUploadsOf` on the real schema). The form's save:
  each refusal and no answer said under the button with the edits kept, a
  new feast's id kept across tries, and the lock while planning. The
  question sheet's failed send and *Send*. `RingHereRow` with notifications off on Android and
  refused in a browser.
- **The real-schema harness**: a refused feast edit is put back on the
  phone at the next checkpoint.
- **A structural test** (`test/structure/feast_absence_test.dart`): no file
  under `features/feast/presentation/` other than `feast_view_models.dart`,
  `feast_week_row.dart` and `feast_form_sheet.dart` reads the local run, and nothing calls
  `FeastRunRepository.start` except the controller's tap paths.
- **Simulator** (`integration_test/feast_test.dart` and
  `integration_test/feast_online_test.dart`): the server played by
  `support/feast_server.dart`, now a fake of `RemoteFeastRunRepository`
  (reads, starts, replies, a doorbell, and a switch for *unreachable*). The
  existing walk keeps its steps, and three new cases:
  - **a cold open with no local run**: the fake server has an `asking` run
    the phone has never synced; open `/feasts/<id>/planning` as a push tap
    does; the question shows, and the fake records **no start**;
  - **offline, then back**: the fake refuses reads; the screen says *Can't
    reach Ansi*, starts nothing; mid-run it greys under *Offline*; the fake
    answers; the run shows;
  - **the form while planning**: read-only with *Stop planning*; stopped,
    it unlocks; a save made while the real database has a run going is
    refused under the button, the edit kept.
  The cold open also sends an answer with the server unreachable: the sheet
  stays, the answer chosen, and *Send* sends it once it is back.
  Run once locally on the iOS Simulator, and on Android through the `sim`
  dispatch, which needs the owner's OK.

## Decision log

- 2026-12-17 — After the first real use of `v0.46.0` replaced a live run,
  the owner ruled the device must stop deciding from its local copy (*"This
  needs to be a much more robust system, and should not be phone based /
  local"*) and asked for the design to be drawn first.
- 2026-12-17 — **Postgres functions, not an edge function**, for start,
  read and reply: one transaction each, the feast's row lock serialises
  starts, no cold start, and RLS and the column grants apply to the read
  as they do to sync. `feast-plan` keeps doing the work.
- 2026-12-17 — **The spike** (the three functions and a guard, against the
  shared local stack's real 0069–0070 schema, inside one transaction rolled
  back, so nothing was kept and pg_net sent nothing): a start, the same call
  retried, another phone opening with its own id, *Start over* naming a
  stale run and naming the going one all answered as the tables above say;
  the read showed the run and its dishes, and a stranger's read and start
  saw nothing (`gone`). Realtime was not spiked: it needs the table in a
  publication on a stack of its own.
- 2026-12-17 — The owner ruled the six first questions (*Rulings*). What
  followed from them: **the device insert grants go in 0071**, since the
  start is the only door and old phones get no special handling, which
  also makes a partial unique index on the going run safe; **the edit
  guard raises `23514`**, a code the connector already drops without
  sticking, with a constraint name the banner recognises; **taking a
  planning feast off the Week is refused** rather than stopping the run;
  **the doorbell is `postgres_changes` under the table's RLS**, with a
  Broadcast fallback only if it ever carried a column the cook can't read;
  **the safety read is every 20 s**, under a silent socket's worst case;
  **the strip waits 3 s** so a rejoin never flickers it.
- 2026-12-17 — The owner ruled the last question, **recipe and week-line
  edits are not refused** while a feast plans (ruling 7), and signed the
  plan off to build as drawn.

- 2026-12-17 — **Built.** Decisions the drawing left open:
  **Realtime proven** on an isolated stack at 0071: a member of the home
  heard every change to the run's row, a stranger heard none, and the
  event's columns are only those a member may select (no inputs, setup,
  best plan or lease). **A refused delete** of a feast writes the feast and
  each dish: the banner reads every refusal naming one feast as one change.
  **A tap that waits to catch up** shows a spinner page (*Catching up with
  Ansi…*), not a busy button. **The form opens the server's read** when
  what has synced says a run is going, or the server refused a save for
  it, and stays locked until the read says it stopped. **The form's save
  waits for this device's uploads first** (up to 10 s, and not at all
  offline), so a recipe made a moment ago is on the server, **and for its
  row to come down** (up to 10 s) before it closes, so the Week and
  planning read the saved feast. **The Week's `−` and the
  kitchen have no planning check** (ruling 9). **The device's
  insert-only upload path is gone**, since no table uses it now. **Android
  asks for notifications after sign-in** under its own key, and the
  exact-alarm ask follows under another. **The three simulator cases are their own file**
  (`integration_test/feast_online_test.dart`), self-seeded, so they run in
  minutes without the full walk.

## Step-done checklist

- [ ] Roadmap row updated: status flipped, one line on what shipped and what
      was deliberately deferred.
- [x] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [x] `make test-sim FILE=feast` and `FILE=feast_online` run on the iPhone
      17 Pro simulator against the local stack at 0071 with `feast_save`:
      both pass.
- [ ] Tech-debt rows added for corners knowingly cut.
- [ ] Migration `0071`'s cloud push recorded in the roadmap row and the
      `docs/cloud-setup.md` ledger.
- [ ] `make ci` green.
