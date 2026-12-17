# Exec plan: Feast planning talks to the server, not to its local copy

- **Status:** draft — designed and drawn as proposed (`feast.html`), awaiting the owner's sign-off; nothing built
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after the first real use of `v0.46.0`)
- **Created:** 2026-12-17
- **Ships as:** `v0.46.1`

## Goal

A feast's planning run lives on the server, and the phone asks the server
about it directly. Opening the planning screen, from a push, a refresh or a
link, shows the run the server has: it never starts one because this
phone's synced copy has not caught up, never says a feast is gone because a
row is missing here, and never replaces a run another phone (or this one)
is waiting on. Every word a cook sends says *sending*, *sent* or *couldn't
send*. PowerSync keeps carrying the kept plan, the ticks, the nudges and
the Week's badge, so cooking on the day stays offline.

Plan [0070](./0070-feast.md) (slice 9) built the server half: the
`feast-plan` step machine, its triggers, the watchdog and the cap. This plan
changes only how a device starts, reads and answers a run, and the one
server rule that let a start replace a run under way. It is its own plan
because 0070 is already the record of nine slices; 0070's slice 9 points
here for the device side.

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

## The rule

- **The server is the only truth for a planning run.** A device starts,
  reads and answers a run by calling the server, online. What the device has
  synced about a run is a hint, used for one thing only: the Week row's
  *planning* and *a question* badge.
- **Nothing is concluded from a missing local row.** A missing feast, plan,
  kitchen or recipe on this device means *not here yet* until either the
  server says otherwise or this device has caught up (see *Caught up*). The
  words for it are *Catching up*, never *gone*, *not planned* or *nothing
  under way*.
- **Starting is a tap, and the server decides.** A run starts only from a
  *Plan* tap, carried to the screen as an intent. Opening the screen any
  other way (a push, a refresh, a link, the back button) only reads. And a
  tap only asks: the server answers with the run already going, the plan
  already kept, the run waiting on a choice, or a new run.
- **At most one run of a feast is going at a time, and only an explicit
  *Start over* naming that run replaces it.** The server holds this for
  every caller, old builds included.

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

## The server API (migration `0071_feast_planning_online.sql`)

Three Postgres functions, called with `supabase.rpc` as the signed-in
cook (PostgREST, the same JWT PowerSync uses), not edge functions: each is
one short transaction, has no cold start, and can lock the feast's row so
two phones tapping at once are served in turn. The run's steps are kicked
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
  second.
- `p_mode`:
  - `plan` (the Week title of a feast with no plan, the timeline's *Plan the
    feast*): starts only when nothing is going, no plan is kept at all, and
    no run of this fingerprint is waiting on a choice.
  - `plan_again` (the form's *Plan the feast* after an edit, *plan again* on
    the row or the timeline): as `plan`, but a kept plan from other inputs
    does not stop it.
  - `start_over` (the button of that name): replaces `p_replace`, the run
    the cook was looking at, if it is still the newest. If someone else
    started over first, the answer is their run.
- `p_inputs`, `p_dishes`: what 0069's insert grants take today (the inputs,
  each dish's `dish`, `title`, `recipe_id` and `payload`), checked for shape
  and size here (1–40 dishes, `inputs.dishes` equal to their count).
  `requested_by` is the caller's member row in the feast's home, found here,
  never taken from the device.

| Answer | When | The screen |
|---|---|---|
| `{outcome: "started", run_id}` | a new run was made (or this `p_run` was made before) | follows the run |
| `{outcome: "going", run_id, same_inputs}` | a run is going; nothing new was made | follows it; `same_inputs: false` adds the *older inputs* note |
| `{outcome: "planned", same_inputs}` | `plan`/`plan_again` found a kept plan it must not replace | *Ready* |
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

**First answer wins** is decided here, at once, and the step still applies
replies in order. A `before insert` trigger on `feast_run_reply` takes the
same row lock, so a v0.46.0 phone's direct insert cannot slip between.

### The guards (for every caller, old builds included)

- **`feast_run_start_guard`**, `before insert` on `feast_run`: locks the
  feast's row and **swallows the insert** (returns null, so the upload
  succeeds and nothing is written) when the server would not start one:
  a run of the feast is going, or a plan of the same fingerprint is kept,
  or the newest run of that fingerprint waits on a choice. It shares one
  SQL helper with `feast_plan_start`'s `plan_again` mode, so the two rules
  cannot drift. The RPC's own insert passes it (it has replaced the old run
  first).
- **`feast_run_dish_guard`**, `before insert` on `feast_run_dish`: swallows
  a dish whose run does not exist, so a swallowed run's dishes are not
  refused (`23503`) and dropped with a sync error.
- **`feast-plan` never replaces a going run.** `REPLACEABLE` in
  `store_sql.ts` loses `queued`, `recipes`, `planning` and `asking`; the
  start's `replaceOthers` tidies only older runs that have ended. Replacing
  a going run is the RPC's, under the feast's lock, and only for
  `start_over`.

No unique index is added (0011's doctrine): the lock is the guarantee, and
pgTAP proves it.

### Grants and streams

- `execute` on the three functions to `authenticated`.
- **0069's insert grants on `feast_run`, `feast_run_dish` and
  `feast_run_reply` stay for one release**, behind the guards, because
  v0.46.0 phones still insert. Revoking them now would turn every v0.46.0
  *Plan* tap into a dropped write (`42501`), shown as a sync error. The
  release after removes them (migration `0072`), with the streams below.
- **`feast_run` keeps syncing**, for the Week row's badge only (and the
  v0.46.0 screens). **`feast_run_dish`** syncs for v0.46.0 only; the
  release after takes it out of both stream files and the new build's
  schema. The new build stops reading it now.

## Live: polling, with Realtime as an open question

The planning screen reads `feast_planning` on a loop while it is open:

- every **4 s** while a run is going (`queued`, `recipes`, `planning`),
  every **10 s** while it asks (to see an answer from elsewhere), and
  every **2 s** for the 10 s after this phone sent something;
- not at all once the run has ended (*Ready*, *Not quite there*, the cap,
  *Stopped*, a failure) until the cook taps something;
- **at once** on resume (`AppLifecycleState.resumed`, which Flutter web
  raises from `visibilitychange`) and when the network returns;
- after a failure, again at 2, 4, 8 and then every 15 s, with *Try now*.

A browser throttles a hidden tab's timers to about a minute and Android
may kill its socket; neither matters, since the read is a fresh request
and resume reads at once. Each read is one PostgREST call (no function
invocation, no websocket to keep alive). A ten-minute plan watched the
whole time is about 150 reads.

Realtime (`postgres_changes` on `feast_run`, filtered by `feast_id`, with
RLS) would make a change show in well under a second instead of up to four.
It is weighed in *Open questions*: it adds the table to the
`supabase_realtime` publication, a channel's lifecycle on web and Android,
and it still needs the same read on every (re)subscribe, because Realtime
does not replay what a dropped socket missed. Polling stays the truth either
way.

## The states the planning screen draws

| State | When | Says | Can do |
|---|---|---|---|
| **Catching up** | the first read has not answered (up to 10 s) | *Catching up with Ansi…* | Back |
| **Can't reach Ansi** | the first read failed; retrying | *Can't reach Ansi. Planning happens on Ansi's server, so nothing has been started or lost here. This page carries on when the phone is back online.* *Trying again in 8 s* | *Try now*, Back |
| **Offline, as of 01:44** | a later read failed | the last state this phone saw, greyed, under a strip *Offline · as of 01:44 · trying again* | nothing that sends; Back |
| **Going through the recipes** | `queued`, `recipes` | as built | *Stop planning* |
| **Working out the timings** | `planning` | as built | *Stop planning* |
| **A question** | `asking` | the clash sheet, as built | answer, *Later*, *Stop planning* |
| **Sending** | a tap is with the server | the tapped option's arrow becomes a spinner, *Sending…*; the others dim | nothing else sends |
| **Couldn't send** | the call failed | the option turns amber: *Couldn't send. Tap to try again.* | the same tap, same reply id |
| **Answered elsewhere** | `answered` | *Ada answered first: All at 200°. Claude is carrying on.* | — |
| **Older inputs** | going, `same_inputs: false` | an amber line under the stages: *Claude is planning the feast as it was before the last change.* | *Start over* |
| **Ready** | `ready`, `kept`, or `planned` | as built, read with `p_with_plan` | *See the plan* |
| **Not quite there / the cap** | `not_quite`, `capped` | as built | as built |
| **Planning stopped** | `stopped` with no error | *Planning stopped. Nothing more is spent; $0.57 was spent so far.* | *Start over*, Back to the Week |
| **Couldn't plan** | `stopped` with an error | as built | *Try again*, *Copy details* |
| **Not planned** | `show` intent, nothing going, no plan | *Not planned yet.* | *Plan the feast* |
| **Gone** | `feast: null` or `deleted` | *This feast isn't on the Week any more.* | Back to the Week |
| **Past** | `past` | the timeline | — |

The clocks (*0:24*, *2:14*) count from the run's own times against the
read's `now`, so a phone with a wrong clock shows the same as the others.

## The rest of Feast, swept

Every place that reads a missing local row, and what it does instead:

| Where | Today | v0.46.1 |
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

**Where the line falls.** Online, through the three functions: starting,
reading and answering a run. Synced, through PowerSync: the feast, its
dishes and the form; the home's kitchen; the kept plan (`feast_plan`); ticks,
nudges and extra minutes; the breakdown cache; and the run's status for the
Week badge. Cooking on the day needs only the synced side.

## App changes, by file

Domain (pure Dart):

- `features/feast/domain/feast_run.dart` — `FeastRun` and `FeastRunDish`
  parse the read's JSON (`FeastRun.fromJson`) instead of local rows. New
  `FeastPlanningRead` (`now`, the feast or null, the plan summary, the run),
  `FeastStartOutcome` and `FeastReplyOutcome` (sealed, one class per answer
  above), and `FeastPlanIntent { show, plan, planAgain }`.
  `FeastRunRepository` becomes `read(feastId, {withPlan})`,
  `start(request, {mode, replace})`, `reply(runId, kind, {…})`, each taking
  the id it makes itself.
- `features/feast/domain/feast_poll.dart` (new) — the loop's cadence as one
  pure function of the last read, the last send and the failures in a row;
  tested to the second.
- `features/feast/domain/feast_planner.dart` — `open` no longer returns
  gone; inputs are built on demand, behind *Caught up*.

Data:

- `features/feast/data/feast_run_repository_impl.dart` — becomes
  `RemoteFeastRunRepository` over `SupabaseClient.rpc`, with a 10 s deadline
  per call, mapping a network failure to `FeastUnreachable`. The local
  `watchLatest` shrinks to `watchBadge(feastId)` (status only) for
  `feastStanding`.
- `features/feast/data/feast_providers.dart` — the wiring, and
  `feastCaughtUpProvider` (from `PowerSyncDatabase.statusStream`), shared
  with the timeline and the push's *+1 min*.
- `core/sync/schema.dart` — `feast_run_dish` and `feast_run_reply` leave
  the local schema. `connector.dart`'s `insertOnceTables` and
  `insertOnlyTables` keep their feast entries for one release, so an
  upgraded phone's queued v0.46.0 uploads still go up as they would have.

Presentation:

- `feast_planning_controller.dart` — rewritten around the read loop: the
  states in the table, the intent from the route's `extra` (lost on a web
  refresh, which is what makes a refresh only read), the pending send
  (`sending`, `failed`) beside the state, and the last good read kept for
  *Offline, as of*.
- `feast_planning_view.dart` — the new states; *Planning stopped* drawn.
- `feast_question_sheet.dart` — a tapped option shows *Sending…*, then
  closes on `sent`, turns amber on failure, and closes with *answered first*
  on `answered`. The typed answer's send works the same.
- `feast_timeline_view.dart` — *Catching up*, *Fetching your plan…*,
  *Being planned* and the honest *No plan yet*.
- `feast_week_row.dart`, `feast_form_sheet.dart` — the routes carry their
  intent (`plan`, `planAgain`, `show`).
- `core/router/app_router.dart` — `/feasts/:id/planning` reads its intent
  from `extra`, defaulting to `show`.
- `features/push/presentation/push_runner.dart` — *+1 min* waits for
  *Caught up* (above).

### Notifications on Android, in the same release

- **Asked once on first launch after sign-in.** `PushRunner`, when the
  session is ready on Android (not web), calls the timers' `askOnce()`,
  which already asks for notifications once per install and remembers it
  (`timers/data/local_timer_platform.dart`). The exact-alarm page stays
  where it is, on the first timer (Open questions). The first feast timer
  then finds the question already asked and asks nothing.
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

## Rollout with v0.46.0 phones in the field

One order: **deploy-supabase first** (migration `0071`, `feast-plan` with
the `REPLACEABLE` change), **then the release**.

- From the deploy, **the incident cannot recur, even on v0.46.0**: an old
  phone's start while a run goes, or for a plan already kept, is swallowed
  by the guard, and the old phone then shows the run the server has once
  its local copy catches up (PowerSync drops the local row the server never
  kept at the next checkpoint). An old phone's *Start over* while a run goes
  does nothing until it is updated; the release note says to update both
  phones.
- Old phones' replies still insert straight, under the same row lock, and
  the first that fits still wins.
- v0.46.1 neither inserts runs nor reads `feast_run_dish`. The release after
  (`0072`) revokes the device insert grants, drops `feast_run_dish` from the
  streams, and removes the connector's feast entries, once both phones are
  on v0.46.1 or later.
- `docs/cloud-setup.md` gains its ledger entry when `0071` reaches cloud;
  `docs/release.md` §3d says `no tour` for the release (nothing moves).

## Tests

- **pgTAP** (`supabase/tests/feast_planning_online.sql`): each start answer
  in the table; a retried `p_run` returns the same run; two `start_over`
  calls naming the same run make one new run; `start_over` naming a stale
  run replaces nothing; a direct insert (as v0.46.0) while a run goes, or
  for a kept plan of its fingerprint, writes nothing, and its dishes
  neither; each reply answer, an answer after another's is `answered`, a
  retried `p_reply` returns the same; the read shows no other home's feast,
  no ungranted column (`inputs`, the lease), and `replaced` runs never;
  `feast_run_message` still unreadable. Rows in
  `rls_household_isolation.sql` for the three functions. Proved on an
  isolated stack (`ansiproof`), never the shared one.
- **Deno** (`feast-plan/step.test.ts`, `store_sql`): a start never replaces
  a going run; `REPLACEABLE` holds no going status.
- **Dart, unit**: `feast_poll.dart`'s cadence; `FeastRun.fromJson` over the
  read's JSON (the fixture is the spike's real output); the controller's
  states from a fake repository: the cold open with no local rows that
  reads `asking` shows the question and calls `start` zero times; a failed
  first read is *Can't reach Ansi*, not gone; a failed read later keeps the
  last state as *Offline*; `answered`, `moved`, a failed send and its retry
  with the same id; `show` never starts, whatever the read says.
  `RemoteFeastRunRepository` against a fake `rpc`. `RingHereRow` with
  notifications off on Android and refused in a browser.
- **A structural test** (`test/structure/feast_absence_test.dart`): no file
  under `features/feast/presentation/` other than `feast_view_models.dart`
  and `feast_week_row.dart` reads the local run, and nothing calls
  `FeastRunRepository.start` except the controller's tap paths. This is the
  bug class's guard.
- **Simulator** (`integration_test/feast_test.dart`): the server played by
  `support/feast_server.dart`, now a fake of `RemoteFeastRunRepository`
  (reads, starts, replies, with a switch for *unreachable*). The existing
  walk keeps its steps, and two new cases:
  - **a cold open with no local run**: the fake server has an `asking` run
    the phone has never synced; open `/feasts/<id>/planning` as a push tap
    does; the question shows, and the fake records **no start**;
  - **offline, then back**: the fake refuses reads; the screen says *Can't
    reach Ansi*, starts nothing; the fake answers; the run shows.
  Run once locally on the iOS Simulator, and on Android through the `sim`
  dispatch, which needs the owner's OK.

## Open questions

1. **How the screen hears about changes.**
   - A. Polling the read every 4 s while something is going, at once on
     resume and reconnect. *(recommended: one path, nothing to keep alive,
     and the up-to-4 s lag is invisible in a minutes-long plan)*
   - B. Realtime as a doorbell (any change to the feast's run → read at
     once), with A's loop slowed to every 20 s as the safety net. Faster
     to show a question; one more moving part on web and Android.
   - C. Realtime only. Not recommended: a dropped socket misses changes
     silently.
2. **What may start a run when the screen opens.**
   - A. Only a *Plan* tap, carried as the route's intent; a push, a
     refresh, a link or the back button only read, and a feast with nothing
     going shows *Not planned yet* with *Plan the feast*. *(recommended: a
     question's push tapped after someone pressed Stop would otherwise
     start a paid run)*
   - B. Any open starts when the server says nothing is going and no plan
     is kept (the direction as first agreed).
3. **A run going from inputs that have changed since** (the feast edited on
   another phone mid-plan).
   - A. Keep planning it; the screen says so, with *Start over*.
     *(recommended: a phone whose copy is behind computes a different
     fingerprint, so an automatic replace is the incident again)*
   - B. Replace it automatically on the next *Plan* tap.
   - C. Stop it and ask the cook which to keep.
4. **v0.46.0 phones during the rollout.**
   - A. The server swallows their starts while a run goes or a plan is
     kept; their insert grants are revoked one release later.
     *(recommended: old phones are safe from the deploy on, and nobody sees a
     sync error)*
   - B. Revoke the insert grants now; an old phone's *Plan* tap shows a
     dropped-write error until it updates.
5. **The screen when the network drops mid-run.**
   - A. Keep the last state this phone saw, greyed, under *Offline · as of
     01:44*; nothing can be sent until it is back. *(recommended: the
     question stays readable)*
   - B. Replace it with the *Can't reach Ansi* card.
6. **Android's notification ask on first launch.**
   - A. The system's own dialog straight after sign-in, notifications only;
     the exact-alarm page stays on the first timer. *(recommended: one
     dialog, and the exact-alarm page is a trip into Settings)*
   - B. Both at launch.
   - C. A one-line Ansi sheet first (*Timers and Claude's questions ring
     here*), then the system dialog.

## Decision log

- 2026-12-17 — After the first real use of `v0.46.0` replaced a live run,
  the owner ruled the device must stop deciding from its local copy (*"This
  needs to be a much more robust system, and should not be phone based /
  local"*) and asked for the design to be drawn first.
- 2026-12-17 — **Postgres functions, not an edge function**, for start,
  read and reply: one transaction each, the feast's row lock serialises
  starts, no cold start, and RLS and the column grants apply to the read
  as they do to sync. `feast-plan` keeps doing the work.
- 2026-12-17 — **The fingerprint never replaces a going run by itself**:
  only `start_over` naming the run does (*Open questions* 3).
- 2026-12-17 — **The spike** (the three functions and the guard, against
  the shared local stack's real 0069–0070 schema, inside one transaction
  rolled back, so nothing was kept and pg_net sent nothing): a start, the
  same call retried, another phone opening with its own id, a direct insert
  as v0.46.0 does, *Start over* naming a stale run and naming the going one
  all answered as the tables above say; the read showed the run and its
  dishes, and a stranger's read and start saw nothing (`gone`). Realtime
  was not spiked: it needs the table in a publication on a stack of its
  own.

## Step-done checklist

- [ ] Roadmap row updated: status flipped, one line on what shipped and what
      was deliberately deferred.
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [ ] `make test-sim FILE=feast` run on a booted simulator, the two new
      cases included, and the result recorded here.
- [ ] Tech-debt rows added for corners knowingly cut (the `0072` revoke and
      stream drop, owed the release after).
- [ ] Migration `0071`'s cloud push recorded in the roadmap row and the
      `docs/cloud-setup.md` ledger.
- [ ] `make ci` green.
