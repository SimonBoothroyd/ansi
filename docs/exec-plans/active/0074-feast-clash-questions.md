# Exec plan: Feast clash questions, asked whole

- **Status:** proposed — drawn in [`feast.html`](../../product-specs/board/feast.html) (*Oven questions, asked whole*); the open questions at the foot await the owner. No code yet.
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after the first real Christmas run on `v0.47.0`)
- **Created:** 2026-12-17

## Goal

When a feast's dishes clash, Claude works out every clash on one oven (or
one pair of hands) across a stretch of the day, and asks the cook **one**
question whose options are each a whole plan for that stretch. A dish moved
off its recipe's temperature cooks for a time that follows the temperature,
and the option says so. Nothing is ever cooked early to wait for the table.
Clashes far apart in the day are separate questions, asked one after
another, each built on the answers already given. The checker holds the
arithmetic, so a plan that moves a dish without moving its time cannot be
saved.

## What went wrong

Simon's first real Christmas: Nut Roast, Mash, Yorkshire Puddings, Roasties,
Easy Vegan Gravy and Sage & Onion Stuffing, eaten at 14:00, one cook, one oven
with four shelf places, five hob rings. The oven tasks want four
temperatures: nut roast 180°C, stuffing 160°C, roasties 200°C, Yorkshires
220°C. The collation asked one pair at a time:

1. *The roasties want 200°C for their last hour and the Yorkshires want 220°C
   for their last 35 min… How do you want to play it?* — Both at 220 / Both
   at 200 / Roasties done early. He answered *Both at 200°C*.
2. *The stuffing balls want 160°C, but the oven will be at 200°C… What about
   the stuffing?* — Bake at 200 too / Bake early, let wait about an hour and
   a half / Bake with nut roast at 180 and wait over an hour.

The cause is the collation prompt's *"Ask about every such clash, however
small… One question at a time"*: the model obeyed it, pair by pair. Three
more faults showed:

- Nothing said what happens to a dish's **time** when its temperature moves.
  *Both at 200* left the Yorkshires 20° cooler for their recipe's minutes,
  and the checker passed it: it never compares a task's oven figure with
  the recipe's (the setup carries no recipe figure at all), and
  `timerCutShort` counts minutes as if every oven were at the recipe's
  figure.
- *Done early, let wait* was offered twice. The stuffing's breakdown hold is
  loose enough that `waitsTooLong` let a ninety-minute wait through.
- The second question's options were not built on the first answer: *Bake
  with nut roast at 180* named an oven the first answer had already set to
  200.

## Rulings (binding)

1. *"This needs to be solved holistically… earlier answers impact later
   questions."* Claude works out every clash on an oven first, then asks one
   question whose options are complete oven plans for that stretch. One
   answer settles them all.
2. *"Claude should suggest putting things in for longer / shorter based on
   the temps."* A dish moved off its recipe's temperature cooks longer
   cooler or shorter hotter, and the option says so: *Stuffing at 200° for
   20 min instead of 160° for 30*.
3. *"'Bake early' i.e. before the rest — no. We never will."* Never offer to
   cook a dish early so it waits for the table: in the prompt, and in the
   checker.
4. *"Semi-group problems if they overlap temporally."* Clashes that overlap
   in time, or chain into each other, are one question. A clash early in the
   day and an unrelated one later are separate questions, each asked with
   the earlier answers settled.

## The design

### 1. Stretches, and one question each

A **clash** is a rule the cook decides: one oven wanted at two temperatures
(`ovenTwoTemperatures`), an oven's shelves or the hob's rings over-full
(`stationDoubleBooked`), more hands-on work than cooks (`tooManyHands`), or a
result waiting past its hold (`waitsTooLong`). Each clash has a **span**: from
the earliest start to the latest end of the tasks it names (for a wait, from
the result's end to what it waits for).

A **stretch** is clashes gathered by time:

- two clashes on the **same thing** (the same oven, the hob, the cooks'
  hands) are one stretch when their spans overlap or touch, directly or
  through other clashes between them (12:50–13:50 and 13:25–14:00 chain into
  12:50–14:00);
- a wait joins the stretch of any clash that shares a task with it; one that
  shares none is a stretch of its own;
- clashes on different things stay separate stretches even when they
  overlap in time, unless they share a task.

One question per stretch, never one per pair. The stretch nearest the table
is asked first (latest end first; on a tie, the oven before the hob before
the hands), and Claude replans with each answer and checks again before the
next. Why that order: a feast is timed back from serving, so the stretch at
the table decides when every dish goes in, and that sets when its earlier
work must be done. Asked the other way, a morning answer is built on a draft
oven that the oven's answer may then move, and has to be asked again. The
brief put it as *time order*: this is open question 1.

### 2. Who finds the stretches: the checker

| | The model works them out | The checker computes them |
|---|---|---|
| How | The prompt defines a stretch; the model reads its own draft | `check_plan` returns `clashes`, the stretches of its own violations |
| Proof | Paid runs only | Unit tests and the parity corpus, no spend |
| Risk | Interval arithmetic in thinking; the Christmas run shows it drifting back to pairs | One more function in the bundle; its answer is only as good as the draft it is given |
| Prompt | Longer: the definition in full | Shorter: *ask one question per stretch check_plan lists* |

**Recommended: the checker computes them.** Grouping spans is arithmetic, not
judgement: the checker does it the same way every time and it is proven
without a paid run. The judgement stays the model's: what plans to offer for
a stretch. This is not a code-side patch over the model: the model still
asks, words and plans; the checker reports what it already measures, grouped.

The draft matters, so the prompt says how to make it: every dish at its
recipe's figure and times, timed back from serving, checked before anything
is asked. A draft that dodged a clash by baking early fails the new
`offHeatTooLong` rule (§4), so it cannot hide one.

### 3. Time follows temperature

**The rule the model follows.** A dish may cook at another temperature, at
most 40° from its recipe's figure, for **1% less time for every degree
hotter, and 1% more for every degree cooler**: the recipe's minutes × (100 −
(set − recipe)) / 100. The recipe's range goes through the rule at both
ends; the low end rounds up to a whole minute, the high end up to the next 5
minutes, and the plan keeps within it. Stuffing at 160° for 25–30 min is
15–20 min at 200° (40° hotter, 40% shorter); Yorkshires at 220° for 20 min are
24–25 min at 200°. A dish split across a change of temperature (roasties at
200° for 50 min, then 220° for the last 10) works each part through the rule,
and the parts together make up its recipe time.

The rate is the common kitchen rule of thumb, about 10% a 10°C, kept to 40°
either way so a bake is never pushed into another dish. A bake that rises
(Yorkshires, pastry, bread) rises less cooler, and a roast browns more
hotter: the option says so in its line, and the cook decides.

**What a plan records.** Nothing new on the plan task:

| | Where it is |
|---|---|
| Set figure | `station.temp_c`, as today |
| Set minutes | `minutes`, as today |
| Recipe minutes | `timer`, the recipe's range behind the task, as today |
| Recipe figure | **new:** `temp_c` on each breakdown task's entry in the setup's `holds`, from the breakdown's own `temp_c` (oven tasks only) |

The setup is saved with the plan (`feast_plan.setup`), so the timeline and
the checker read the recipe's figure from the same place. A helper beside
`_breakdownTasks` in `feast_check.dart`, `feastRecipeFigure(task, setup)`,
answers *the recipe's figure for this plan task*, by the same keep-an-id or
cite-every-ref match the holds use, and is the one reader for the checker
and the timeline's *200° · recipe 160°* pill. The breakdown's prompt and
schema do not change (it already records the figure), so its version stays
and no cached breakdown is paid for again.

**What the checker allows and refuses.** In `feast_check.dart`, all pure
Dart, compiled into the bundle:

- **`ovenFarFromRecipe`** (new): an oven task that cooks (not a warming task,
  `isWarming`) is set more than 40° from its recipe's figure. *"Bake the
  stuffing balls" (Sage & Onion Stuffing) is set at 220°C, 60° over its
  recipe's 160°C. A dish moves at most 40° from its recipe.* A task with no
  recipe figure (an old setup, a breakdown with none) is not held to one.
- **`timerCutShort`** counts recipe minutes: a covering oven task's minutes
  count as minutes × 100 / (100 − Δ), Δ = set − recipe, so a hotter minute is
  worth more than one. Overlapping covering tasks count the smaller worth
  for the minutes they share. *"Yorkshires bake" runs 20 min at 200°C, 20°
  under its recipe's 220°C: that is 17 recipe minutes, and the recipe gives
  timer:yorkshire-puddings.6.1 at least 20 min.*
- **`timerRunsLong`** (new): when any covering task is moved (Δ ≠ 0), the
  recipe minutes may not pass the timer's high end by more than 10. *"Bake
  the nut roast" runs 60 min at 200°C, 20° over its recipe's 180°C: that is
  75 recipe minutes, and the recipe gives timer:nut-roast.3.1 at most 60.* At
  the recipe's own figure the high end is the cook's, as today. The 10
  minutes' grace covers rounding up to the next 5 at any Δ up to 40.
- **`offHeatTooLong`** (new; ruling 3): a dish's last heated task (oven or
  hob) ends more than 15 minutes, plus its after-work, before serving. Its
  after-work is the length of the longest chain of the dish's tasks after it
  that are hands-on or cover a recipe timer (the nut roast's 10-minute
  stand); a passive task with no timer is waiting and counts for nothing.
  *"Bake the stuffing balls" comes off the heat at 12:30, 90 min before
  serving at 14:00. A hot dish comes off the heat at most 15 min before the
  table, after its recipe's own rest.* A dish with no heated task is not
  held to it.
- **Unchanged:** `ovenTwoTemperatures`, `stationDoubleBooked`, the holds.

The arithmetic is in doubles, which dart2js and the VM compute alike; the
parity corpus is what proves it.

**The stretches** are a separate function, `feastClashStretches(setup, plan,
violations)`, so `checkFeast`'s list keeps its shape and the app's amber
clashes do not change. `feastServerCheck` answers `{ok, violations,
clashes}`, each clash `{when: "12:50–14:00", on: "oven" | "hob" | "hands" |
"timing", tasks: [...], violations: [indexes]}`, nearest the table first.
`app/tool/feast_check.dart --json` answers the same object, so the eval
runner's `check_plan` matches the server's.

**How parity stays proven.** `make feast-bundle` rebuilds the bundle and the
corpus; `tool/feast_parity.dart` takes a third fixture,
`__fixtures__/feast_christmas.json` (§7), and emits its plans and these
mutants: the stuffing at 220° (too far), the nut roast at 200° for its full 60
(runs long), the Yorkshires at 200° for their recipe 20 (cut short), the
roasties split across a change (passes), the stuffing baked at 12:00 and
left (off the heat too long), a plan whose clashes make two stretches, and
one whose two clashes share a task across things. Every existing line's
expected answer gains `clashes`, so the corpus is regenerated whole and the
Deno smoke runs every line; `app.yml` fails on a stale bundle or corpus, as
now.

### 4. Never early

Ruling 3 lives in three places: the prompt (*never offer to cook a dish
early so it waits*), the checker (`offHeatTooLong`, above), and the options
(a plan that fails the checker cannot be offered, because the prompt says to
check every option before offering it). The 15 minutes is open question 4.

### 5. `ask_cook`'s shape

Three shapes were weighed for an option that is a whole oven plan:

1. **As now:** a label and one sentence. Four dishes' moves do not fit one
   sentence a phone can read.
2. **A label, a sentence and lines:** the sentence is the oven through the
   stretch; one short line per dish in the oven, in the order they go in.
3. **A mini oven timeline per option**, structured (spans and temperatures),
   drawn as a strip. Heavy for the model to write, easy to get out of step
   with the plan it then writes, and on a phone two or three strips read
   worse than two or three lines.

**Recommended: 2.** The schema (strict, as now):

```
{ topic, when, question, options: [{ label, description, lines }] }
```

- `when`: the stretch the question settles, as `12:50–14:00`. The sheet's
  kicker reads *The oven · 12:50 to 14:00*, and a later sheet's *Settled* row
  carries it.
- `lines`: strings, one per dish in the stretch (empty for a question that
  moves no dish): *Nut roast · 13:00–13:50 · 200° for 50 min, not 180° for
  60*. A dish at its own figure says so: *Roasties · 13:00–14:00 · their own
  200°*.
- 2 or 3 options, down from 2 to 4: each is now a whole plan, and three is
  what a phone holds before the sheet scrolls twice. *Something else* stays.

Lines are words, not numbers: an option is a proposal, and the plan the
model writes after the answer is what the checker holds. A phone on
`v0.47.0` reads a new question with its label and description and ignores
`when` and `lines`, so it still shows the oven sentence: no relay is needed.

### 6. A later question carries the earlier answers

- **In the conversation**, as now: each answer is the `ask_cook` tool result,
  and the model replans and checks before the next question. The prompt
  says a later question builds on every answer and never reopens one, and
  that a later option that would undo an answer is not offered.
- **On the sheet**: the run's `answers` gain `when`, copied from the
  question when the answer is applied (`step.ts`, `answered`), and the sheet
  draws them above the question as *Settled* rows: *The oven · 12:50 to
  14:00 · 200°, then 220° for the last 10 min · you chose*. Answers without
  `when` (runs from before) draw as the planning screen's rows do today.
- The question's own words say what the answer fixed when it is why the
  question exists: *With the nut roast going in at 13:00, its mix and the
  stuffing onions both want you from 11:45 to 12:15.*

## The prompt, as it would read

Only the changed parts of `supabase/functions/_shared/prompts/feast.ts`.
The breakdown prompt does not change.

### `<asking>` (replaces the whole section)

```
<asking>
Ask the cook with ask_cook only about a real clash, which is theirs to
decide: one oven wanted at two temperatures at once, more dishes than an
oven has shelves, a dish that would wait longer than it holds, more
hands-on work at once than there are cooks, or any other trade-off only the
cook can make. Never settle one yourself, however small: give the ways out
as the options. Never ask what the setup, the recipes or an earlier answer
already settle, or for permission to go on.

Before you ask anything, draft the whole plan with every dish at its
recipe's temperature and times, timed back from serving, and check it.
check_plan lists the clashes gathered into stretches of the day: clashes
that overlap in time or chain into each other are one stretch. Ask one
question per stretch, never one per pair: work out every clash in the
stretch together, and offer whole plans for it, so that one answer settles
them all. Ask about the stretches in the order check_plan lists them,
nearest the table first. After each answer, replan with it kept and check
again before you ask about the next stretch. A later question builds on
every earlier answer: never reopen one, and never offer an option that
would undo one.

Each option is a whole plan for its stretch: the oven's temperature through
it, when each dish goes in and comes out, and what each dish moved off its
recipe does instead. Check every option before you offer it: offer only
plans that would pass. Give 2 or 3 options; the cook may always answer in
their own words instead.

Never offer to cook a dish early so that it waits for the table. A hot dish
comes off the heat no more than 15 minutes before serving, after its
recipe's own rest.

Word each question and option the way a friend helping in the kitchen would
say it: short, plain, everyday kitchen words. Ask about the thing itself
("Which plan for the oven?", "Stuffing onions first, at 11:15?"), never about
your model of it (no "capacity", "slot", "station", "constraint", "turn",
"sequence", "stretch"). when is the stretch the question settles, as
12:50–14:00. An option's label is a few words. Its description is one short
sentence on the oven through the stretch, or on what happens if the cook
picks it. Its lines are one each for the dishes in the stretch, in the order
they go in: the dish, its times, and its temperature and minutes, with the
recipe's beside them when they differ ("Stuffing · 13:40–14:00 · 200° for 20
min, not 160° for 25–30"; "Roasties · 13:00–14:00 · their own 200°"). A
question that moves no dish has no lines. Use the dish names the cook uses
and times like 13:25.
</asking>
```

### `<oven>` (new section, after `<planning>`)

```
<oven>
- An oven holds one temperature at a time and one dish per shelf. Give each
  oven task its shelf and the temperature to set. The recipe's figure is the
  breakdown's temp_c: set it unless the cook's answer moves the dish. Never
  convert between fan and conventional, and never ask which an oven is.
- A dish may cook at another temperature, at most 40° from its recipe's
  figure, and its time follows: 1% shorter for every degree hotter, 1%
  longer for every degree cooler. Work both ends of the recipe's range
  through it, round the low end up to a whole minute and the high end up to
  the next 5 minutes, and keep within it. Stuffing at 160° for 25–30 min is
  15–20 min at 200°; Yorkshires at 220° for 20 min are 24–25 min at 200°.
- The oven may change temperature during a stretch (200°, then 220° for the
  last 10 minutes). Every dish in it at the change cooks at the new
  temperature from then: work each part through the rule, and the parts
  together make up the recipe's time.
- Moving a dish is the cook's choice, offered as an option or named in
  their answer, never your own. Say in its line what the move changes: a
  bake that rises (Yorkshires, pastry, bread) rises less cooler; a roast
  browns more hotter.
</oven>
```

The `<planning>` bullet *An oven holds one temperature at a time… never ask
which an oven is* moves into `<oven>` and is deleted from `<planning>`; the
other planning bullets stay word for word.

### The tools

`ask_cook`'s description:

```
Asks the cook one question about one stretch of the day and waits for the
answer. Give when (the stretch, as 12:50–14:00) and 2 or 3 options, each a
whole plan for the stretch: a few words, one short sentence, and a line per
dish in it. The cook may pick one or answer in their own words. Returns
{answer}, the label picked or the cook's words.
```

`check_plan`'s description gains one sentence:

```
… Returns {ok, violations, clashes}: each violation a rule and a sentence
naming the tasks and times; clashes gathers the ones the cook decides into
stretches of the day, nearest the table first, each with its when and its
tasks. Ask one question per stretch. …
```

`ASK_COOK_SCHEMA` gains `when` (a string: *The stretch of the day it
settles, as 12:50–14:00.*) and each option `lines` (an array of strings: *One
per dish in the stretch, in the order they go in.*), both required, as the
strict tool wants; `options`' description becomes *Two or three.*

## The Christmas question, worked

The draft at every recipe's figure, eaten at 14:00: the oven on at 12:40;
roasties' oil heating from 12:50 and the potatoes in 13:00–14:00 at 200°;
the nut roast 12:50–13:50 at 180° and standing to 14:00; the Yorkshires' fat
in at 13:25, batter 13:30–13:50, pushed down and back for 13:50–14:00 at 220°;
the stuffing 13:30–14:00 at 160°. Every oven clash overlaps or chains into
the next: one stretch on the oven, **12:50–14:00**, one question.

| | Recipe | A · All at 200° | B · 200°, then 220° for the last 10 |
|---|---|---|---|
| Roasties | 200°, 60 min | 13:00–14:00 at 200° (their own) | 13:00–13:50 at 200°, 13:50–14:00 at 220° (50 + 12.5 = 62.5 recipe min) |
| Nut roast | 180°, 60 min, stands 10 | 13:00–13:50 at 200° (48 → 50 min), stands to 14:00 | the same, out before the change |
| Stuffing | 160°, 25–30 min | 13:40–14:00 at 200° (15–20 min) | 13:30–13:50 at 200°, out at the change, 10 min to the table |
| Yorkshires | 220°, fat 5, 20 + 10 min | fat in 13:14, batter 13:20–13:45 at 200° (24 → 25), back 13:45–14:00 (12 → 15); rise a bit less | fat in 13:19, batter 13:25–13:50 at 200°, pushed down, back at their own 220° 13:50–14:00 |
| Shelves | 4 | all four 13:40–13:50 | all four 13:30–13:50 |

Not offered, and why:

- *All at 220°*, or 220° from 13:25 for the Yorkshires' whole bake: the
  stuffing would be 60° over its 160°, past the 40° a dish may move, and it
  cannot be out of the way first without waiting.
- Anything baked early to wait (*Roasties done early*, *Bake early, let
  wait*): ruling 3, and `offHeatTooLong`.

The later, separate question: with the oven settled (nut roast in at 13:00),
the nut roast's mix and the stuffing's onions (fried gently for 30 minutes,
stirred) both want the one cook from 11:45 to 12:15. That stretch is on the
hands, ends before the oven's begins, and is asked second: *Onions on low,
stirred between jobs* or *Onions first, on their own* (prep starts at 10:00,
half an hour earlier). Both frames are on the board.

## Building it

One lane, in this order; each step lands with its tests.

1. **The checker.** `FeastHold.tempC` (from `feastSetupFor` and
   `FeastBreakdown.holds`, serialised as `temp_c`), `feastRecipeFigure`,
   `ovenFarFromRecipe`, recipe minutes in `timerCutShort`, `timerRunsLong`,
   `offHeatTooLong`, `feastClashStretches`; `feastServerCheck` and
   `tool/feast_check.dart --json` answer `clashes`. Tests in
   `test/features/feast/feast_check_test.dart`, one group per rule, plus the
   Christmas fixture's plans. `make feast-bundle`.
2. **The prompt and tools.** The text above; `ASK_COOK_SCHEMA`; the example
   fixture's `ask_cook` rewritten to the new shape; `feast.test.ts` holds it
   to the schema; `step.ts`'s `readQuestion` reads `when` and `lines`, and
   `answered` copies `when` onto the answer (`RunAnswer.when`).
3. **The sheet.** `FeastQuestion` reads `when` and each option's `lines`;
   `feast_question_sheet.dart` draws the kicker with `when`, the lines under
   each option, and the *Settled* rows; `FeastRunAnswer.when`. Widget tests
   for a whole-oven question and a later one with a settled answer; the
   board's frames re-verified.
4. **The eval.** `score_feast.ts` counts per topic how many questions'
   `when` overlap (*asked in pairs*, should be 0), checks the order (each
   later question's stretch ends no later than the one before), options
   2–3, and lines on every oven option; the oven fact's *cook named* figures
   read the picked option's lines as well as its label. The local Christmas
   case's ruling *Yorkshires may wait* is rewritten (ruling 3), and a new
   local case, `christmas-six`, is built with `build_feast_case.ts` (§7).
5. **The paid runs** (§7), on the owner's go.

The product spec's feast lines, `app/lib/features/feast/README.md`,
`supabase/functions/feast-plan/README.md` and the board's existing *A clash*
frame change in the step that makes them true.

## Test plan

### Free (CI and local)

- `feast_check_test.dart`: each new rule fires and stays quiet; recipe
  minutes for hotter, cooler, split and overlapping tasks; the 40° edge; the
  10-minute grace at Δ = 40; after-work with a stand, a hands-on task and a
  passive wait; a cold dish with no heated task; stretches that chain, touch,
  sit apart, cross things with and without a shared task, and their order.
- **A new committed fixture**,
  `supabase/functions/_shared/prompts/__fixtures__/feast_christmas.json`: the
  six dishes as a setup (serve 14:00, one cook, one oven with four shelves,
  five rings, the timers, the holds with `temp_c`: 180, 160, 200, 220), task
  labels in our own words and no recipe text (the recipes stay local), and
  four plans: `at_recipe` (the draft: one oven stretch 12:50–14:00 and one
  hands stretch 11:45–12:15), `all_200` and `200_then_220` (both pass), and
  `baked_early` (fails `offHeatTooLong`). The app parses and checks it in
  `feast_schema_example_test.dart`'s pattern; the TS side holds its shapes.
- `__fixtures__/feast_example.json` keeps passing; its `ask_cook` gains `when`
  and `lines`. `testdata/parity.jsonl` is regenerated with both fixtures and
  the mutants in §3, and the Deno smoke runs every line.
- `step.test.ts`: an answer carries its question's `when`; a question with
  `lines` is stored and pushed as before.
- `score_feast.test.ts`: the new question scores, on hand-written runs.

### Paid (the owner's OK first; nothing runs without it)

Through `runner/run_feast_live.ts` on Opus 5.5 at high, the function's own
pin, measured against the billed Christmas runs (about $1.00 a run with
breakdowns). Whole-plan options mean more thinking, so each run is put at
about half as much again.

| Runs | Case | Proves | Estimate |
|---|---|---|---|
| 3 | `christmas-six` (new: the six dishes, one cook, four shelves, five rings, 14:00) | one oven question for 12:50–14:00 with 2–3 whole plans; times follow the rule; nothing early; a hands question, if any, asked after it | about $4.50 |
| 2 | `christmas` (the five-dish case, two cooks) | the same on the case the old prompt asked four questions of | about $3.00 |
| 2 | `sunday-roast` (the sprouts at 240° against the roasties) | an oven clash with one dish far off; the 40° limit in a real plan | about $2.50 |
| 1 | `weeknight` (no oven clash) | no question that isn't a clash | about $1.00 |
| | | **Total** | **about $11; run with `--max-usd 15`** |

The first `christmas-six` run is best answered live by the owner; its
answers then become the case's `cook_script`, and the other two run from it.
A run that misbehaves (pairs again, an early option, a moved dish at its
recipe time) is fixed in the prompt and the same case run again, never
patched with a code-side rule over the model's words; each re-run is about
$1.50.

## Open questions

1. **Which stretch is asked first?** The brief said *time order*.
   **Recommend nearest the table first**, working back: the plan is timed
   back from serving, the stretch at the table fixes when each dish goes in,
   and an earlier stretch's options depend on it, rarely the reverse. Asked
   earliest first, the morning question is built on a draft oven the oven's
   answer then moves, and is asked again. If the owner wants earliest
   first, it is one sort in `feastClashStretches` and one phrase in the
   prompt.
2. **Clashes on different things at the same time** (the oven and one
   cook's hands, both in the last 15 minutes). **Recommend separate
   questions**, the oven's first, unless they share a task. One question
   about the oven *and* the hands is too much for a phone sheet, and the
   oven's answer is what moves the hands.
3. **The rate and the limit.** **Recommend 1% a degree and 40° either way.**
   It is the kitchen rule of thumb (about 10% a 10°C), it gives the owner's
   own example (stuffing 200° for 20 min, not 160° for 30), and 40° is what
   stops *All at 220°* putting the stuffing at 220°.
4. **How early is early?** **Recommend 15 minutes off the heat, after the
   recipe's own rest, for every hot dish, oven and hob alike.** Mash boiled
   at noon is the same fault as stuffing baked at noon. A dish served cold
   (a trifle, a cake) with no cooling time in its recipe would be refused:
   **recommend no exemption until such a dish is planned**, then a breakdown
   mark for it.
5. **A rising bake made cooler** (the Yorkshires at 200°). **Recommend
   allowed, and said in its line** (*rise a bit less*): the cook chose *Both
   at 200* once, and it is theirs to choose. No checker exception.
6. **The oven climbing to a new temperature** (200° to 220° takes a few
   minutes). **Recommend not modelled**: the change sits at the start of the
   hotter part, and the option's line says when to turn it up.
7. **`lines` as words or numbers.** **Recommend words.** Numbers (dish id,
   temperature, minutes) would let the sheet colour each line by its dish,
   but an option is a proposal; the plan after the answer is what is
   checked. Revisit if the sheet wants the dish colours.
8. **The timeline's moved dish.** **Recommend a pill on the dish's oven
   block, *200° · recipe 160°*, and the Now card's words with both**
   (*Stuffing in at 200° for 20 min (recipe: 160° for 25–30)*), read from
   the saved setup by `feastRecipeFigure`. Not drawn yet: a frame when the
   owner agrees.

## Decision log

- 2026-12-17 — Designed after the first real Christmas run on `v0.47.0`,
  under the owner's four rulings. The checker computes the stretches; the
  model words and plans the options. `ask_cook` keeps words, gaining `when`
  and per-option `lines`. Time follows temperature at 1% a degree within
  40°, held by the checker in recipe minutes. Nothing new on the plan task:
  the recipe's figure rides in the setup's holds. Awaiting the owner on the
  open questions.

## Step-done checklist

- [ ] Roadmap row updated: status flipped, one line on what shipped and what
      was deliberately deferred.
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [ ] Feature steps: `make test-sim` run on a booted simulator (the UI paths
      CI can't reach), and the result recorded here.
- [ ] Tech-debt rows **added** for corners knowingly cut, and **retired** (or
      narrowed) for debt this step paid off.
- [ ] New migrations or seed changes? None planned: `answers` and `question`
      are jsonb already.
- [ ] `make ci` green.
