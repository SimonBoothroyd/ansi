# Feature: feast

**Plan:** [0070 — Feast](../../../../docs/exec-plans/active/0070-feast.md).

Several recipes on one Week meal, cooked from one plan for the day: the prep
first, then every step in a human order on clock times, sharing one oven and
one hob between however many cooks there are, all landing on the table at the
serving time. Nobody is named: everyone cooks from the one plan, and whoever
is free takes the next job. The feast says only how many are cooking, 1 to 4,
and the plan never has more hands-on jobs going at once than that. An agent writes the plan and the app checks it. So far: the
domain and the checker, each recipe's breakdown with its synced cache, the
feast on the Week with its form, the home's kitchen, planning up to a saved
plan, and the plan's timeline, live on the feast's day: ticks, *Nudge*, the
kitchen's Now card, and the plan's own timers and prompts on this device,
and every timer ringing on every device of the home by push
([`features/push`](../push/README.md)).

## Layout

```
feast/
  domain/            PURE DART
    feast_clock.dart   minutes since the day's midnight ⇄ "13:30"
    feast_json.dart    strict readers: a bad field throws naming its path
    feast_setup.dart   FeastSetup — the kitchen (ovens and their shelves,
                       hob rings), how many cook, the dishes, the serving time,
                       and the recipe work every plan must cover
    feast_plan.dart    FeastPlan · FeastTask (hands or passive, a start and a
                       length, a station, what it waits on, how long
                       its result holds, the recipe work it covers, its timer)
                       · nudged()
    feast_check.dart   checkFeast() — every rule, one message each ·
                       feastCheckReport() — the command's whole job
    feast_recipe_payload.dart  feastRecipePayload() — one recipe at its
                       servings as the `feast` function is sent it, with
                       its required_sources (the eval's builder, byte for
                       byte)
    feast_breakdown_key.dart   feastBreakdownKey() · the model pin and
                       schema version, mirrored from the function
    feast_breakdown.dart       FeastBreakdown · feastBreakdownProblems()
    feast_breakdowns.dart      FeastBreakdowns.forMeal() — cache, fetch the
                       misses, check, store
    feast_breakdown_repository.dart · feast_relay.dart   the two seams
    feast.dart         Feast · FeastDraft (the form) · feastCooksFromRow() ·
                       Scale to and its result line · feastPlanAffected()
    home_kitchen.dart  HomeKitchen — ovens (shelves, sheets per shelf) and
                       hob rings by size; toSetup() for the agent
    feast_inputs.dart  a recipe as this week cooks it · the setup · the
                       first turn · feastFingerprint()
    feast_collation.dart       FeastConversation (kept on the phone) ·
                       FeastCollation — the loop over ask_cook, check_plan
                       and submit_plan
    feast_planner.dart FeastPlanner — where planning stands, the recipes,
                       the conversation, the plan kept
    feast_spend.dart   each call's usage in dollars
    feast_repository.dart      FeastRepository · HomeKitchenRepository
    feast_live.dart    FeastLive — ticks and nudges, replayed over the plan ·
                       feastKeptAt() · feastNow() — the Now card's reading ·
                       feastTimersDue() · feastJobsStarting() · feastJobsLine()
    feast_timeline.dart        FeastTimeline — a lane per dish, where each
                       task sits across it (FeastSlot), each task's place
                       in the kitchen's words, the kitchen's free time and
                       the lane that says it, the oven's temperature, the
                       Timers, the phone's column and thin bars ·
                       feastDishLook() — a dish's hue and pattern
  data/
    remote_feast_relay.dart    EdgeFeastRelay — the `feast` function's event
                       stream, its two waits, its failures
    feast_breakdown_repository_impl.dart   the cache on PowerSync
    feast_repository_impl.dart feasts, plans and the kitchen on PowerSync
    feast_conversation_store_impl.dart     the local-only conversation
    feast_providers.dart       the wiring
  presentation/
    feast_week_row.dart        the Week's row, and where its title goes
    feast_form_sheet.dart      New feast · Edit
    feast_kitchen_form.dart    the kitchen's chips, on Account and once in
                       planning
    feast_planning_controller.dart · feast_planning_view.dart   planning
    feast_question_sheet.dart  Claude's question
    feast_timeline_view.dart   the plan's page: frame A from 1024 (full
                       screen), frame C below it in one column
    feast_timeline_lanes.dart  the drawing: dish lanes, blocks, free time,
                       the oven strips and pills, the serving and now lines
    feast_timers_list.dart     the Timers, and the phone's Timers sheet
    feast_now_card.dart        the Now card, After that, and Nudge
    feast_on_the_day.dart      FeastOnTheDay — the feast armed on this
                       device: its timers start themselves, its jobs prompt
    feast_dish_palette.dart    the five hues, their patterns, the words
                       on them, and the dish key
    feast_view_models.dart     the live reads, and a feast's standing
app/tool/feast_check.dart   the checker as a command, for the eval
```

## The model plans; the app checks

The setup comes from the app and the cook, never from the model, and a plan
is held to it by `checkFeast`. Each broken rule is a short message in clock
times and the tasks' own words, e.g. *The oven is at 180°C for "Roast cooks"
(Roast) and 220°C for "Yorkshires bake" (Yorkshires) at 13:20. An oven has one
temperature.* The rules:

- every id is unique, every dish has a task, and every reference (dish,
  waited-on task, oven, shelf, ring) is one the setup has
- the waits never go round in a circle
- nothing starts before the day's midnight (everything is cooked on the day)
- everything is done by the serving time
- a task starts after everything it waits on has finished
- a result waits no longer than it holds: for whatever follows it, or for
  the table when nothing does
- an oven has one temperature at a time
- one shelf or ring holds one thing at a time
- no more hands-on tasks at once than there are cooks (`tooManyHands`; a
  passive task takes nobody's hands)
- every piece of recipe work the setup names (`step:…`, `timer:…`,
  `line:…`) is covered by some task

A plan is JSON in the model's own terms: clock times as `"13:30"`, lengths in
whole minutes, stations as `{"oven": "main", "shelf": 1, "temp_c": 200}` or
`{"hob": 2}`. Keys a reader does not know are ignored, a task's `cook`
among them. The setup's `cooks` is a whole number from 1 to 4; a list (an
old setup's named cooks) reads as its length, held to 1..4.

## Ticks and Nudge

`FeastPlan.nudged(minutes, started:)` slides every task that has not started
by the nudge, later or earlier. A started task stays where it is. Nothing is
replanned: a clash the shift causes is what `checkFeast` reports.

Ticks, nudges and a timer's extra minutes are kept apart from the plan, in
small synced tables, so two phones never overwrite each other's: `feast_tick`, one row per feast
and task (a UUIDv5 of both; an undo sets `deleted_at`, a tick again clears
it), and `feast_nudge`, one row per nudge with its `minutes` and `kept`, the
task ids that stayed put (started by then, or ticked: `feastKeptAt`), and
`feast_extension`, one row per *+1 min* (or −1 min) on one task's timer with
its `minutes` (`FeastRepository.extend`), which lengthens that task, its
start unmoved (`FeastLive.extended`, applied after the nudges). Each
row carries the plan's `planned_at`, and `watchLive` keeps only the rows of
the plan the feast has now, so a plan made again starts clean. `FeastLive`
replays the nudges over the saved plan in the order they were made; the page
and the device's runner both read that plan. Anyone can tick any job, and
only on the feast's day; a nudge needs no connection and never calls the
agent.

## On the day

The page leads with one Now card for the kitchen (`feastNow`): a hands job
not ticked by its end holds it in amber (*N minutes over*, the longest over
first); a tick before a job's end is *N minutes ahead* until that end, with
what is due next and what is still going; else the job under way with its
progress, or how long is free till the next, or *Nothing left to do*. Under
it, on a wide screen only, the soft *After that* card; then *Nudge*. A nudged
plan has the checker run on it again, and what clashes now replaces the
clashes kept with it.

The Now card arms `FeastOnTheDay` wherever it shows, so the clock's own
reading decides, as it does for the card (keep-alive, so it stays armed with
the page closed; each arming starts fresh). Every 15 seconds and on every change it reads
`clockProvider` and the live plan: it starts each ringing task
(`FeastTask.rings`: a timer, or a rest with no place) that is running and not
ticked, with what its plan has left of it (`CookTimers.startFeast`); it stops
the timer of a task ticked anywhere; it fires each job's *start by* prompt
once as its start comes round (`TimerPlatform.prompt`); a feast timer the
cook stops is a tick; a held timer follows its plan's end (`CookTimers
.retime`), so *+1 min* pressed anywhere moves it here; and a minute the cook
gives or takes a held timer here is written as an extension, so it moves
everywhere. The server also rings every timer by push on every device of
the home as it ends (`features/push`, `feast-ring`): a phone that holds the
timer shows no push for it. *Ring on this phone* is the Timers sheet's foot;
on a wide screen *Ring on this tablet* sits under *Also ringing on*, below
the side column's timers.

## Breakdowns and their cache

The plan's first pass breaks each recipe into tasks, one model call a
recipe. `feastRecipePayload` builds what the function is sent: the recipe
at the meal's servings (the scale and every amount kept to four places, a
pinch left as it is), its lines with their notes, its method as tokens, and
`required_sources`, the work its tasks must cover between them (every line
whose note is work, then each step and its timers). It is the eval's
builder, and `evals/runner/__fixtures__/feast_recipe_turn.json` holds the
two to one answer.

The answer is cached for the household in `feast_breakdown`, synced to
every home, under `feastBreakdownKey`: a sha-256 of the canonical JSON of
the recipe as sent, `feastBreakdownSchemaVersion` and `feastModelPin`. An
edited recipe, other servings, a new prompt or schema (its version moves
with it, held by `feast.test.ts`) or a new model is a new key, so the cache
simply misses; nothing is ever invalidated. The pin, the version and the
client's two waits mirror the TypeScript, and the tests read the TypeScript
to keep them in step.

`FeastBreakdowns.forMeal` reads each recipe from the cache, asks for the
misses three at a time, reads and checks each answer, and caches only one
that passes. A refusal, an unreadable answer or a failed call comes back as
`FeastBreakdownMissing` and is never cached. A row's id is a UUIDv5 of the
household and the key, and the connector uploads the table insert-once, so
two phones that break one recipe down at once write one row.

## The feast and its plan

A feast is a `feast` row and one ordinary meal per dish (`plan_entry` with
`feast_id`), so shopping and Cook read the dishes as any meal and the Week
draws the feast as one row at its first dish. Every dish is made for the
same whole number: everyone eating, or the Scale to dish's own servings.

Planning (`FeastPlanner`, driven by `FeastPlanningController`): the home's
kitchen first, once; the recipes as this week cooks them through
`FeastBreakdowns`; the first turn, `{title, day, servings, setup,
breakdowns}`, exactly as the function reads it, with the timers and holds
kept back for the checker; then the loop. Each `ask_cook` is a sheet whose
tap sends `{answer}`; `check_plan` and `submit_plan` run `checkFeast`; a
passing submit is saved to `feast_plan` for every phone. The conversation
is kept in the local-only `feast_conversation` table after every step, so
leaving loses at most the call in flight. At the round's limit the best go
is shown with what still clashes: *Keep planning* sends the next round (to
`feastMaxRounds`), *Start over* keeps the recipes and the spend, and *Use
it as it is* saves the best go with its clashes.

`feast_plan` has one row per feast (a UUIDv5 of the feast). Besides the
plan it says who is planning on which phone, so another phone shows *Being
planned on …* rather than paying twice. Its `fingerprint`
(`feastFingerprint`) covers each dish's breakdown key, the time, how many
cook and the kitchen; when it no longer matches and no phone is planning, the
Week row says *plan again*.

## The timeline

The plan's page draws the saved plan against the setup it was checked
against, never against the kitchen or the feast as they are now.
`FeastTimeline` gives a lane to each dish with anything in the plan, and to
nothing else: no lane for an oven's place or a hob ring, so nothing is drawn
twice. Every task of a dish sits in its lane, in the oven, on the hob,
resting or in your hands. Across the lane (`FeastSlot`) what cooks or waits
keeps the whole width; a hands-on job while its dish cooks sits over the
right 56% of it; two hands-on jobs of one dish at once take half each, and
nothing is narrower. Each task says where it is (`placeOf`: *Oven · top
shelf*, *Oven 2 · bottom shelf*, *Hob · ring 1*, nothing for a rest), the
shelf read from the home's kitchen while it still matches the plan's.
Free time is the kitchen's: a stretch when no dish needs hands, hatched
behind every lane, its words in the first lane with nothing in it
(`freeLane`), and none when every lane is busy. The phone's column puts
jobs that overlap side by side (`feastSideBySide`), never more than the
cooks. A task that waits alone with no station (resting, cooling) is in the
Timers with an hourglass.

From 1024 it is frame A, full screen: the wide shell drops its rail on
`/feasts/:id` (`ansiFullScreenLocation` in `shared/ansi_wide_shell.dart`),
and *‹ Week* is the way back: a lane per dish under its letter and name.
The oven has no lane: its figure is a strip beside the clock, one per oven
and numbered when there are two, and each change, like the first pan on, is
a dashed line across every lane with its pill. A job for hands over its
dish's cooking is edged in white and always two lines tall, so a short one
looks longer than it lasts; where that would reach the next thing in its
part of the lane or the lane's end, it moves up to end just above it. The
cooking block's words keep clear of it. Five dishes in landscape and four in portrait read in full; a block
too narrow for its words (about 44 points inside) shows its dish's letter,
from about a dozen dishes, and a word too long for its block is cut with
"…". Below 1024 it is frame C: the whole plan in one column, the same for
everyone.
The clock (`clockProvider`) moves the now line, fades what has ended and
fills a running timer; on any other day nothing moves and nothing ticks. A
ticked job is ruled through and greyed, and leaves the Timers. A plan kept
with its clashes shows them in amber, and a plan the feast has moved on from
shows *plan again*, which plans again.

Dish colours are the five Okabe–Ito hues in dish order, striped for dishes
6–10 and dotted for 11–15 (`feastDishLook`, `feast_dish_palette.dart`).
Colour is never the only cue: every block names its task, every rail carries
its dish's letter, and the dish key (`FeastDishKey`: the tablet's side
column, the phone's Timers sheet) names each colour. Every word on a dish's
colour reads at 4.5 to 1 or better: `onSolid` on a solid (on a plate of the
solid where a pattern runs), `onTint` on a tint, the running fill and the
pattern.

What counts as cooking is one getter, `FeastTask.isHeated`, read by the
checker's dry prep and the timeline's *first pan on*. Everything on the oven
or the hob is heat but a warm-up (`isWarmUp`): a passive oven job that waits
on nothing, has no timer and covers no recipe line.

*Copy last week* (`SqlitePlanningRepository.copyLastWeek`) copies a feast as
a feast: its row and its dishes, without its plan, under ids that follow
from the source and the target week (`copiedFeastRowId`), so two phones
copying at once write one feast.

## The command

```
cd app
dart run tool/feast_check.dart input.json          # ok, or one rule per line
dart run tool/feast_check.dart --json input.json   # the same as JSON
```

The input is `{"setup": …, "plan": …}`. Exit 0 passes, 1 breaks a rule, 2 is
not a setup and a plan. It runs the same Dart as the app, so the eval never
keeps a second copy of the rules.

## Tests

`test/features/feast/`: the clock, reading and writing a plan, the nudge, and
each rule against one small passing dinner (`feast_fixture.dart`) changed
one field at a time. The payload against the shared fixture; the key, each
input missing it; reading and checking a breakdown; the event stream, the
waits and the failures over a fake function; the service over fakes; and
the cache on the real PowerSync schema, two phones included. The feast's
repositories on the real schema; the form, the kitchen and what makes a
plan out of date; the loop over a scripted function
(`feast_planning_loop_test.dart`); the first turn against the function's
`collate_turn`; the row, the form, the kitchen and the question sheet. The timeline's layout
(`feast_timeline_test.dart`) and its page on a tablet and a phone
(`feast_timeline_view_test.dart`): a lane per dish and only dishes, place
words, the oven's strips and pills, a job over its dish's cooking and how a
stretched one meets the next, the one
column and jobs side by side, narrow lanes, clashes kept, out of date, a
sixty-task plan, the palette and its contrast, the dish key, and the words
read in the real fonts at five dishes on 1180 and four on a portrait 1032,
and on the day the Now card in each state, After that, a tick and its undo,
*Nudge* and what it keeps, a nudged plan re-checked, and nothing live on
another day. A copied week, ticks and nudges and a re-plan's reset in
`feast_repository_impl_test.dart`; every Now card, the timers due and the
*start by* points in `feast_live_test.dart`; the runner over fakes in
`feast_on_the_day_test.dart`. The simulator smoke
(`integration_test/feast_test.dart`) drives the whole flow over the real
stack with the function scripted, the timeline included: its dish lanes,
the ovens' strips and each oven block's place, the phone's one column and its Timers, the page on the
day mid-cook with `clockProvider` set (the ovens' timers started by
themselves), the day's first jobs prompting, ticked and nudged, and next
week copied with the feast.
Its scripted plan reads as a real one: two cooks, never three jobs at once,
both ovens and two rings,
the dry prep grouped first, every job named for its dish.
pgTAP: `supabase/tests/feast_breakdown.sql`, `supabase/tests/feast.sql`,
`supabase/tests/feast_live.sql`.
