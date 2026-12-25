# Feature: feast

**Plan:** [0070 — Feast](../../../../docs/exec-plans/active/0070-feast.md).

Several recipes on one Week meal, cooked from one plan for the day: the prep
first, then every step in a human order on clock times, sharing one oven and
one hob between however many cooks there are, all landing on the table at the
serving time. Nobody is named: everyone cooks from the one plan, and whoever
is free takes the next job. The feast says only how many are cooking, 1 to 4,
and the plan never has more hands-on jobs going at once than that. An agent
writes the plan on the server (`supabase/functions/feast-plan`) and the
app's own checker, compiled for it, holds the plan to the rules. So far: the
domain and the checker, each recipe's breakdown with its synced cache, the
feast on the Week with its form, the home's kitchen, planning on the server
up to a saved plan, and the plan itself, live on the feast's day: what cooks is
put in and taken out with a tap, the kitchen's Now card, its timers and prompts
on this device, every timer ringing on every device of the home by push
([`features/push`](../push/README.md)), and *Edit plan*, ahead of the day or
on it.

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
                       · rings
    feast_check.dart   checkFeast() — every rule, one message each ·
                       feastClashStretches() — the cook's clashes in
                       stretches of the day · feastClashesLeft() — what a
                       moved plan leaves clashing · feastCheckReport() — the
                       command's whole job
    feast_recipe_payload.dart  feastRecipePayload() — one recipe at its
                       servings as a breakdown is asked for it, with its
                       required_sources (the eval's builder, byte for
                       byte) · its JSON, as a run's dish carries it
    feast_breakdown_key.dart   feastBreakdownKey() · the model pin and
                       schema version, mirrored from the function
    feast_breakdown.dart       FeastBreakdown · feastBreakdownProblems()
    feast.dart         Feast · FeastDraft (the form) · feastCooksFromRow() ·
                       Scale to and its result line · feastPlanAffected()
    home_kitchen.dart  HomeKitchen — ovens (shelves, sheets per shelf) and
                       hob rings by size; toSetup() for the agent
    feast_inputs.dart  a recipe as this week cooks it · the setup · the
                       first turn · feastFingerprint() · FeastRunInputs ·
                       feastBegin() — the setup and first turn from a run
    feast_run.dart     FeastRun and its dishes, question and answers, as
                       the server writes them · FeastRunRepository
    feast_planner.dart FeastPlanner — what a feast is planned from, read as
                       planning opens, and the request that asks for it
    feast_spend.dart   formatFeastSpend() — what it cost, in words
    feast_repository.dart      FeastRepository · HomeKitchenRepository
    feast_live.dart    FeastLive — ticks, starts, minutes and edits, replayed
                       over the plan · FeastKitchenNow — what a tap would
                       write (FeastTap) · FeastDay — the plan as it now is
    feast_steps.dart   feastSteps() — a task that cooks is two steps, put in
                       and take out · each one's state, words and button
    feast_now.dart     feastNow() — the Now card's reading ·
                       feastTimersRunning() · feastStepsStarting()
    feast_edit.dart    FeastEditor — a step dropped, changed or taken out,
                       and what that clashes with
    feast_timeline.dart        FeastTimeline — a lane per dish, where each
                       task sits across it (FeastSlot), each task's place
                       in the kitchen's words, the kitchen's free time and
                       the lane that says it, the oven's temperature, the
                       Timers, the phone's column and thin bars ·
                       feastDishLook() — a dish's hue and pattern
    feast_ingredients.dart     FeastIngredients — each task's ingredients with
                       their amounts, and everything the feast needs, one
                       row per ingredient
  server/              the bundle's entry (`dart compile js`)
    feast_server.dart  the four calls the server makes, JSON in and out
    feast_server_main.dart     puts them on globalThis
  data/
    feast_repository_impl.dart feasts, plans and the kitchen on PowerSync
    feast_run_repository_impl.dart    a run asked, read and replied to
    feast_saver_impl.dart      the form's save, through `feast_save`
    feast_taps.dart    a notification's button, kept from a cold start
    feast_providers.dart       the wiring
  presentation/
    feast_week_row.dart        the Week's row, and where its title goes
    feast_form_sheet.dart      New feast · Edit
    feast_kitchen_form.dart    the kitchen's chips, on Account and once in
                       planning
    feast_planning_controller.dart · feast_planning_view.dart   planning:
                       the newest run, shown
    feast_question_sheet.dart  Claude's question: its stretch, each option's
                       line per dish, what earlier answers settled, and
                       Stop planning
    feast_timeline_view.dart   the plan's page and its switch, Steps ·
                       Ingredients · Timeline: full screen from 1024 beside
                       the side column, one column below it
    feast_steps_list.dart      Steps: every task in full, with its amounts
    feast_ingredients_list.dart  Ingredients: what to get out
    feast_timeline_lanes.dart  the Timeline tab's drawing: dish lanes, blocks, free time,
                       the oven strips and pills, the serving and now lines
    feast_timers_list.dart     the Timers, and the phone's Timers sheet
    feast_now_card.dart        the Now card, its buttons, and After that
    feast_hands.dart           FeastHands — what a tap does · the line that
                       says dinner moved, with Undo
    feast_edit_view.dart       Edit plan: drag, change, add, take out
    feast_step_sheet.dart      one step, everything on it changeable
    feast_on_the_day.dart      FeastOnTheDay — the feast armed on this
                       device: what is in rings, its steps prompt
    feast_dish_palette.dart    the five hues, their patterns, the words
                       on them, and the dish key
    feast_view_models.dart     the live reads, and a feast's standing
app/tool/feast_check.dart   the checker as a command, for the eval
app/tool/feast_parity.dart  the bundle's parity corpus, answered by the VM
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
- every hot dish comes off the heat at serving, after only its own rest and
  finishing (`offHeatTooLong`): its last oven or hob task ends no earlier
  than serving less the hands-on or timed tasks of the dish that follow it.
  A passive wait with no timer counts for nothing, so a dish cooked early to
  wait is refused; a sauce or a mash kept on a low ring is still on the heat.
  A cold dish, with no oven or hob task, is never held to it
- a recipe timer runs at least its low end (`timerCutShort`) at the
  recipe's own oven figure. A dish moved to a figure its recipe does not give
  (the setup's holds carry the breakdown's `temp_c`) runs as long as the cook
  says, shorter or longer; there is no time–temperature rule
- an oven has one temperature at a time
- one shelf or ring holds one thing at a time
- no more hands-on tasks at once than there are cooks (`tooManyHands`; a
  passive task takes nobody's hands)
- every piece of recipe work the setup names (`step:…`, `timer:…`,
  `line:…`) is covered by some task

The clashes that are the cook's to decide (one oven at two temperatures, a
shelf or ring wanted twice, more hands-on work than cooks, a wait past its
hold) are gathered by `feastClashStretches` into stretches of the day: two
on the same oven, the hob or the hands are one stretch when their times
overlap or touch, directly or through others, and two that share a task are
one whatever they are on (`mixed`). Stretches come earliest first, each with
its `when` (`12:50–14:00`), its tasks and its violations. The planner asks
one question per stretch, in that order.

A plan is JSON in the model's own terms: clock times as `"13:30"`, lengths in
whole minutes, stations as `{"oven": "main", "shelf": 1, "temp_c": 200}` or
`{"hob": 2}`. Keys a reader does not know are ignored, a task's `cook`
among them. The setup's `cooks` is a whole number from 1 to 4; a list (an
old setup's named cooks) reads as its length, held to 1..4.

## In, out and done

A task that cooks or heats is two steps (`feastSteps`): *put in* at its start
and *take out* at its end, each at its own time in the list. *It's in* writes a
start and the take-out step counts down from it; *It's out* is the tick. A job
for the hands, or one with no place, is one step. Something that goes on in the
same place within a few minutes (the oil heats, then the potatoes go in it) has
no way out between: the next step's button ends the first. A rest that waits on
something starts itself with the tap that takes that out. **Nothing else starts
by itself**: a timer runs from when someone said so, never from the plan's
clock.

Every tap is a `FeastTap`: the tasks it ends, the tasks it starts, and the
minutes it costs dinner (`slip`). The plan follows what happened. Something in
six minutes late comes out six minutes late, and only what that pushes past the
serving time moves dinner; everything not yet started slides by the same
minutes, so it still lands together. Slack is used first, and early costs
nothing. The page says so once, with *Undo*, which takes the whole tap back.
*+5 min* on something ready lengthens it from now, and what waits on it moves.

These are kept apart from the plan, in small synced tables, so two phones never
overwrite each other's:

| Table | A row | Id |
|---|---|---|
| `feast_tick` | a task done | UUIDv5 of feast and task |
| `feast_start` | a task in, on or begun, and when | UUIDv5 of feast and task |
| `feast_nudge` | minutes everything not in `kept` slid by | UUIDv5 of the tap that cost them |
| `feast_extension` | minutes added to one task | its own |
| `feast_edit` | one change to the plan: tasks as they now are (null: taken out), dinner's time | its own |

An undo sets `deleted_at`. Each row carries the plan's `planned_at`, and
`watchLive` keeps only the rows of the plan the feast has now, so a plan made
again starts clean. `FeastDay.of` replays them over the saved plan: the edits
in order, then the starts, the minutes and the slips. The page, the runner and
the server's rings read the same result. Anyone can tap any step, only on the
feast's day; none of it needs a connection or calls the agent.

## On the day

The page leads with one Now card for the kitchen (`feastNow`): what has to come
out, the longest waiting first; then what is due in; both with their buttons on
the card. Then a hands job not ticked by its end, in amber (*N minutes over*);
a tick before a job's end is *N minutes ahead* until that end; else the job
under way, or how long is free till the next, or *Nothing left to do*. Its
*Then* names whatever else is due by now before what is still to come, and
never the way out of something nobody has put in. On a wide screen the soft
*After that* card is under it. On a phone the foot always shows the next thing
out and its countdown; a tap goes to its step.

A plan the kitchen has moved has the checker run on it again, and what clashes
now replaces the clashes kept with it. Only what a cook can still act on is
said (`feastClashesLeft`): clashes between steps still to do, never one about
what is done, and nothing about the table.

The Now card arms `FeastOnTheDay` wherever it shows, so the clock's own
reading decides, as it does for the card (keep-alive, so it stays armed with
the page closed; each arming starts fresh). Every 15 seconds and on every
change it reads `clockProvider` and the live plan: it holds a timer for each
task that is in and rings (`FeastTask.rings`: passive, with a length), with
what it has left (`CookTimers.startFeast`), and stops it once it is ticked or
the start is taken back; it prompts each step once as its time comes round
(`TimerPlatform.prompt`), with *It's in* on the notification where that is what
the step wants; a feast timer the cook stops is *It's out*; a held timer
follows its plan's end (`CookTimers.retime`), so a minute given anywhere moves
it here; and a minute given to a held timer here is written as an extension.
The server also rings every timer by push on every device of the home as it
ends (`features/push`, `feast-ring`): a phone that holds the timer shows no
push for it. *Ring on this phone* is the Timers sheet's foot; on a wide screen
*Ring on this tablet* sits under *Also ringing on*, below the side column's
timers.

## Edit plan

The pencil (*Edit* on a wide screen) turns the steps into cards to drag. The
cook picks the order and `FeastEditor` works out the times, on this device: a
step dropped takes the first time that fits between its new neighbours, what
waits on it follows no further than it must, and its way out keeps its cooking
time after it. It never goes into the past or above what it needs. What is
cooking is locked; what is done is not shown.

A change that fits is kept at once, with one line and *Undo*. One that clashes
waits, amber where it was put, with the clash in a sentence about this move
only, the nearest time that works (*Move to 13:33*), *Put it back*, or *Keep it
here anyway*. A tap on a step opens `showFeastStepSheet`: its words, when it
starts, how long, where, the oven's figure and what has to come first. *Add a
step* is the same sheet, empty. Taking out a step the recipe asks for says
which step nothing covers any more, and asks.

Edits replace nothing in `feast_plan`. *Plan again* does: a feast with edits
asks first (`sureToPlanAgain`), on the Week row, the plan's page and the form.

## Breakdowns and their cache

The plan's first pass breaks each recipe into tasks, one model call a
recipe. `feastRecipePayload` builds what each is asked with: the recipe at
the meal's servings (the scale and every amount kept to four places, a pinch
left as it is), its lines with their notes, its method as tokens, and
`required_sources`, the work its tasks must cover between them (every line
whose note is work, then each step and its timers). It is the eval's
builder, and `evals/runner/__fixtures__/feast_recipe_turn.json` holds the
two to one answer.

The answer is cached for the household in `feast_breakdown`, synced to
every home, under `feastBreakdownKey`: a sha-256 of the canonical JSON of
the recipe as sent, `feastBreakdownSchemaVersion` and `feastModelPin`. An
edited recipe, other servings, a new prompt or schema (its version moves
with it, held by `feast.test.ts`) or a new model is a new key, so the cache
simply misses; nothing is ever invalidated. The pin and the version mirror
the TypeScript, and the tests read the TypeScript to keep them in step.

The server reads the cache, asks for the misses three at a time, checks each
answer with `feastBreakdownProblems` and caches only one that passes, under
a row id that is a UUIDv5 of the household and the key, so two runs that
break one recipe down at once write one row. The app only reads the cache
by way of the run: a dish found there is *done last time*.

## The feast and its plan

A feast is a `feast` row and one ordinary meal per dish (`plan_entry` with
`feast_id`), so shopping and Cook read the dishes as any meal and the Week
draws the feast as one row at its first dish. Every dish is made for the
same whole number: everyone eating, or the Scale to dish's own servings.

Planning happens on the server, so the phone can be locked or switched off
(`feast-plan`; plan 0070's *Slice 9*), and the phone talks to the server
directly, not through sync (plan 0072). What has synced about a run is only a
hint, for the Week row's badge and the feast form's lock. Everything else is
the server's answer:

- **Reading.** `FeastRunRepository.read` calls `feast_planning`: the feast,
  its plan (with its body only when asked) and its newest run with every
  dish's progress, the question, the answers and who stopped it. Opening the
  planning screen only ever reads. The controller reads again when the run's
  row changes (Realtime on `feast_run`, filtered to the feast: the doorbell,
  carrying nothing but the ring), every 20 s while a run goes, on rejoining
  the channel, when the network comes back and when the app resumes. A read
  in flight queues one more behind it, never two. The rules of when to read
  and what the connection strip says are pure Dart (`feast_live_read.dart`,
  `FeastLink`): a grey *Reconnecting to Ansi* strip 3 s into trouble, an
  amber *Offline* one once a read failed or the last good one is 30 s old,
  when nothing may be sent and the page greys. A first read that fails is
  *Can't reach Ansi*, with a countdown and *Try now*, never *gone*.
- **Starting.** Only a tap starts: *Plan the feast* on a row that reads
  *not planned*, *Plan again*, *Start over*, a form's submit. The tap waits
  for this device to catch up with sync (30 s at most; *can't plan offline*
  otherwise), then `FeastPlanner` reads the kitchen (asked once, first),
  each dish's recipe as this week cooks it, and the fingerprint, and
  `feast_plan_start` decides: started, going (another phone's run, shown),
  waiting, planned, past or gone. One tap keeps one run id across its
  retries, so a lost answer never starts two.
- **Replying.** An answer, *Stop planning*, *Keep planning*, *Allow another
  $5*, *Use it as it is* and *Try again* are each one `feast_plan_reply`,
  under a reply id kept while the same word is retried. It answers sent,
  answered (somebody answered that question first, and who) or moved (the
  run is no longer where the cook saw it; nothing sent). A send shows
  *Sending…*; an answer that failed stays chosen on the open sheet with
  *Couldn't reach Ansi. Your answer is still here.* and *Send*. *Start over*
  names the run it replaces; the recipes already gone through are not paid
  for again, and the spend is carried.
- **The form's save.** The feast form saves through the server
  (`FeastSaver`, `feast_save`): the feast and its dishes in one transaction,
  nothing written on the device until it says yes. It first waits, up to
  10 s, for this device's queued writes to go up (a recipe made a moment
  ago must be on the server), and offline says so at once; after a yes it
  waits for the rows to come down and closes. A refusal or no answer is said under
  the button with the edits kept: *Claude is planning this feast*, *isn't
  on the Week any more*, or *Couldn't reach Ansi*. So the form does not
  save offline. While what has synced says Claude is planning, or a save
  was just refused for it, the form opens locked with *Stop planning* and
  unlocks once the server's read says it stopped.
- **Everything else while it plans.** The server refuses a change to what
  is being planned (the feast's time, cooks, eaters, guests, Scale to, day
  and deletion; its dishes; the home's kitchen) with `23514`
  `feast_planning_under_way`. The Week's `−` and the kitchen write through
  sync like the rest of the app, with no check of their own; the rare
  change refused on upload is dropped by the connector and the banner names
  the feast: *Your change to … wasn't saved.*, with *Open it*. Recipe and
  week-line edits are never refused; they mark the plan out of date as
  before.

`feast_plan` has one row per feast (a UUIDv5 of the feast), written by the
server when a run is ready or kept. Its `fingerprint` (`feastFingerprint`)
covers each dish's breakdown key, the time, how many cook and the kitchen;
when it no longer matches, the Week row says *plan again*. While a run is
going the row says *planning* in grey, and *a question* in amber while it
waits on a cook; both open the planning screen. The server also keeps the
old builds' under-way marker on the plan row; this build neither writes nor
reads it.

## Steps and Ingredients

The plan's page has a switch, *Steps · Ingredients · Timeline*, over the
right-hand side on a wide screen and under the Now card on a phone. It opens
on Steps on both.

**Steps** is every step in time order, a full-width row each: its time (and
the planned one struck through when it has moved), a bar in its dish's colour,
the dish with its place and length, the instruction with no line limit (never
an ellipsis), then its ingredients, amount first. What goes in or comes out has
its button on the row, *It's in* or *It's out*, filled once it is due; a job
for the hands has a circle to tick. A take-out row is tinted and counts down,
and is amber with *+5 min* once time's up. What is due is edged in green, a
hands job not ticked by its end is amber. The oven coming on or changing, five
minutes or more free, and the table are dividers. A done row is struck and
faded where it stands, so nothing moves under a finger, and a tap on its tick
takes it back. The list opens at the first step not done, once what the kitchen
has done is known. The dish's name, with its chevron, opens that recipe at the
step the job comes from (`feastStepOf`), at the feast's servings with the
week's changes, and ticks nothing; on a wide screen the dish key's rows open
the recipes too.

**Ingredients** is everything the feast needs, at its servings with the
week's changes: one row per ingredient, alphabetical, and under it each dish
that uses it with its own amount, never summed. It reads as Shop does: the
shared `AnsiCheckBox`, the amount in mono down the right, a note as on the
recipe's page, struck through when got out. A tap marks it got out, on this
device while the page is open; nothing is saved. Two columns on a wide screen.

`FeastIngredients` joins a task's sources (`step:`, `timer:`, `line:`) to
the recipe's lines. A step's lines go to the hands jobs that cover it, or to
its passive ones when none does; with several, to those whose words name the
ingredient, or to the first when none names it. A line the method only
mentions again is not shown again, and a part of a line says so (*part of
50 g butter*). When a recipe's steps have changed since the plan was made,
that dish's steps show no amounts rather than guessed ones. A job that also
prepares another dish's lines names the dish on each (*4 Parsnips ·
Roasties*).

## The timeline

The Timeline tab is the day at a glance.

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
cooks. A task that waits alone with no station (resting, cooling) has an
hourglass.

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
The clock (`clockProvider`) moves the now line, fades what is over and fills
what is in; on any other day nothing moves and nothing ticks. A tap on a job
ticks it; on something cooking it opens its steps, with their buttons. A ticked
job is ruled through and greyed. The Timers list only what is in. A plan kept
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
dart run tool/feast_check.dart --json input.json   # {violations, clashes}
```

The input is `{"setup": …, "plan": …}`. Exit 0 passes, 1 breaks a rule, 2 is
not a setup and a plan. It runs the same Dart as the app, so the eval never
keeps a second copy of the rules.

## Tests

`test/features/feast/`: the clock, reading and writing a plan, and
each rule against one small passing dinner (`feast_fixture.dart`) changed
one field at a time. The payload against the shared fixture; the key, each
input missing it; reading and checking a breakdown. The feast's
repositories on the real schema; the server's calls against a real
`feast_planning` answer, and the badge from the synced run
(`feast_run_repository_impl_test.dart`), and the form's save against a fake
`rpc` (`feast_saver_impl_test.dart`); when to read and what the strip
says (`feast_live_read_test.dart`); the form, the kitchen and what makes a plan out
of date; the planning screen and its controller against a server played in
memory (`feast_planning_controller_test.dart`: a cold open that reads a
question and starts nothing, a failed read, sends retried under one id,
one start per tap); that only the badge and the form's lock read the synced
run, and only a tap starts one (`test/structure/feast_absence_test.dart`); the first turn against the
function's `collate_turn`; the row, the form, the kitchen and the question
sheet. What each job needs (`feast_ingredients_test.dart`); *Steps* and
*Ingredients* on a tablet and a phone (`feast_steps_test.dart`): every
instruction whole, amounts, dividers, putting in and taking out, time's up,
a tap that moves dinner and its *Undo*, late rows and where it opens. *Edit
plan* over a kitchen that keeps what is tapped (`feast_kitchen.dart`,
`feast_edit_view_test.dart`), and the editor's times and clashes
(`feast_edit_test.dart`). The timeline's layout
(`feast_timeline_test.dart`) and its page on a tablet and a phone
(`feast_timeline_view_test.dart`): a lane per dish and only dishes, place
words, the oven's strips and pills, a job over its dish's cooking and how a
stretched one meets the next, the one
column and jobs side by side, narrow lanes, clashes kept, out of date, a
sixty-task plan, the palette and its contrast, the dish key, and the words
read in the real fonts at five dishes on 1180 and four on a portrait 1032,
and on the day the Now card in each state, After that, a tick and its undo, a
moved plan re-checked, and nothing live on another day. A copied week, every
tap, edit and undo and a re-plan's reset in `feast_repository_impl_test.dart`;
what each tap writes, every Now card, the timers running and the prompts in
`feast_live_test.dart`; each step's words in `feast_step_words_test.dart`; the
runner over fakes in `feast_on_the_day_test.dart`. The simulator smoke
(`integration_test/feast_test.dart`) drives the whole flow over the real
stack with the server played in the app (`support/feast_server.dart`), the
timeline included: its dish lanes,
the ovens' strips and each oven block's place, the phone's one column and its Timers, the page on the
day mid-cook with `clockProvider` set (what is in the ovens counting down),
the day's first steps prompting and started, and next week copied with the
feast.
Its scripted plan reads as a real one: two cooks, never three jobs at once,
both ovens and two rings,
the dry prep grouped first, every job named for its dish.
pgTAP: `supabase/tests/feast_breakdown.sql`, `supabase/tests/feast.sql`,
`supabase/tests/feast_live.sql`, `supabase/tests/feast_run.sql`. The
server's step machine: `supabase/functions/feast-plan/*.test.ts`.
