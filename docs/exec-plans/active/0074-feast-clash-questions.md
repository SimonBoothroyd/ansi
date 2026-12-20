# Exec plan: Feast clash questions, asked whole

- **Status:** shipped as `v0.48.0`; check by patch shipped as `v0.49.0`. The paid Christmas proofs ran on the patch branch (runs 1–6, decision log).
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask, after the first real Christmas run on `v0.47.0`)
- **Created:** 2026-12-17

## Goal

When a feast's dishes clash, Claude works out every clash in a stretch of
the day and asks the cook **one** question about it, each option a whole
plan for that stretch. Stretches far apart are separate questions, asked
earliest first, and each answer holds while the later ones are planned.
Every hot dish comes off the heat at the eat time, after only its recipe's
own rest and finishing: nothing is cooked early to wait. How long a dish
cooks at a temperature its recipe does not give is the cook's call, and
Claude says what it would give it in plain words.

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

The cause was the collation prompt's *"Ask about every such clash, however
small… One question at a time"*. Two more faults showed: *done early, let
wait* was offered twice (the stuffing's hold was loose enough for
`waitsTooLong` to pass a ninety-minute wait), and the second question's
options ignored the first answer (*with nut roast at 180*, when the oven was
already 200).

## Rulings

From the run:

1. *"This needs to be solved holistically… earlier answers impact later
   questions."* Every clash in a stretch is worked out first, and one
   question settles them all, each option a complete plan for the stretch.
2. *"Claude should suggest putting things in for longer / shorter based on
   the temps."*
3. *"'Bake early' i.e. before the rest — no. We never will."*
4. *"Semi-group problems if they overlap temporally."* Clashes that overlap
   or chain are one question; unrelated ones far apart are separate.

On the first draft of this plan:

5. **Time order.** Stretches are asked earliest first. An earlier answer
   holds: the later stretches are planned around it, never reopening it.
6. **No time–temperature rule.** *"None of these, leave it to the human."*
   No formula, no rule of thumb in the prompt, no limit on how far a dish
   moves, and no checker rule tying temperature to time. Claude may say how
   long it would give a moved dish, in its own words, as part of an option;
   the cook picks it or answers with their own. Rising bakes are not a
   special case.
7. **Same time, always.** *"They should come out at the same time
   always!"* Every hot dish finishes at the eat time, apart from its
   recipe's own rest (the nut roast's 10-minute stand). No plating
   allowance.
8. **Christmas only** for the paid proof: three runs, about $4.50, capped at
   $6, run by the owner on his key.

On the build:

9. **A moved dish's time is the cook's, shorter or longer.** A dish set to
   an oven figure its recipe does not give is not held to its timer's low
   end. At the recipe's own figure the low end still holds.
10. **Cold dishes are exempt.** A dish with no oven or hob task is never
    held to the table.

## What was built

### Stretches, found by the checker

A **clash** is a rule the cook decides: one oven at two temperatures
(`ovenTwoTemperatures`), a shelf or ring wanted twice
(`stationDoubleBooked`), more hands-on work than cooks (`tooManyHands`), or
a result waiting past its hold (`waitsTooLong`). Each spans its tasks'
times (a wait, from the result's end to what it waits for).

`feastClashStretches(setup, plan, violations)` in `feast_check.dart`
gathers them: two clashes on the same thing (one oven, the hob, the hands)
are one stretch when their spans overlap or touch, directly or through
clashes between them; clashes that share a task are one stretch whatever
they are on (`on: mixed`). Stretches come earliest first (then by end, then
oven, hob, hands, timing). Every other rule is the plan's to fix and
gathers into none.

The check answer is `{ok, violations, clashes}`, each clash `{when:
"12:50–14:00", on, tasks, violations}` (indexes into the violations):
`feastServerCheck` in the bundle, and `tool/feast_check.dart --json` for
the eval runner. `checkFeast`'s list keeps its shape, so the timeline's
amber is unchanged.

Why the checker and not the model: grouping spans is arithmetic, done the
same way every time and proven without a paid run. The model keeps the
judgement: what plans to offer for a stretch.

### Every hot dish off the heat at the table

`offHeatTooLong`, after `waitsTooLong` in rule order: for each dish with a
heated task (oven or hob, a warm-up aside), its last heated task ends no
earlier than serving less its after-work. The after-work is the longest
chain of the dish's own tasks that wait on it and are hands-on or on a
recipe timer (a stand, a mash, a turn-out); a passive task with no timer is
waiting and counts for nothing, and so does a gap between them. A sauce or
a mash kept on a low ring until serving is heat, so it passes. A cold dish,
with no oven or hob task (a trifle made in the morning), is never held to
it.

*"Stuffing balls in at 200°" (Sage & Onion Stuffing) comes off the heat at
12:55, 65 min before serving at 14:00. Every hot dish comes off the heat at
serving, after only its own rest and finishing.*

### A moved dish's time is the cook's

There is no time–temperature rule: nothing ties a dish's minutes to its
temperature, and no timer has an upper bound. `timerCutShort` holds the
tasks covering a recipe timer to at least its low end only at the recipe's
own oven figure. When any of them is in an oven set to a figure its recipe
does not give, the dish is moved and its time is the cook's (or Claude's
suggestion), shorter or longer.

The recipe's figure comes from the breakdown: the setup's holds carry each
breakdown oven task's `temp_c` (`FeastHold.tempC`), filled by
`feastSetupFor` and `FeastBreakdown.holds` in the app and by
`holdsFromBreakdowns` in the eval runner. A plan task's figures are those of
the breakdown tasks it covers (its own id, or every one whose refs it
cites). A task whose breakdown names no figure, or a setup from before the
field, is not moved, so the low end holds. The breakdown's prompt and schema
already had `temp_c`, so no cached breakdown is paid for again.

### `ask_cook`

```
{ topic, when, question, options: [{ label, description, lines, check }] }
```

Strict, as before. `when` is the stretch (`12:50–14:00`); `lines` are plain
strings, one per dish in the stretch (*Nut roast · 12:50–13:50 · 200° for 60
min, foil on*), empty for a question that moves no dish. Two or three
options; the server still reads two to four, so a fourth is shown rather
than sent back. A phone on `v0.47.0` ignores `when` and `lines` and shows the
label and sentence. `check` is the option's plan's check id (*Check by patch*); the
server keeps it off the sheet.

### Earlier answers carried forward

- In the conversation: each answer is the tool result, and the prompt says
  an answer holds and the later stretches are planned around it.
- On the run: `step.ts` copies the question's `when` onto its answer
  (`RunAnswer.when`, absent on answers from before).
- On the sheet: a *Settled* card above a later question lists every answer
  so far with its stretch and who chose it (*Onions first, on their own ·
  Hands · 11:15 to 11:45 · you chose*). The sheet's title is the topic, with
  the stretch under it (*12:50 to 14:00*), and each option draws its lines:
  the part before the first ` · ` as the dish, the next as its times, the
  rest as said.

## The prompt

The collation prompt's `<asking>` section, as the model reads it:

```
<asking>
Ask the cook with ask_cook only about a real clash, which is theirs to
decide: one oven wanted at two temperatures at once, more dishes than an
oven has shelves, a dish that would wait longer than it holds, more hands-on
work at once than there are cooks, or any other trade-off only the cook can
make. Never settle one yourself, however small: give the ways out as the
options. Never ask what the setup, the recipes or an earlier answer already
settle, or for permission to go on.

Before you ask anything, draft the whole plan with every dish at its
recipe's temperature and times, timed back from serving, and check it.
check_plan gathers the clashes into stretches of the day: clashes that
overlap in time, or chain into each other, are one stretch. Ask one question
per stretch, never one per pair: work out every clash in the stretch
together and offer whole plans for it, so that one answer settles them all.
Ask about the stretches in the order check_plan lists them, earliest first:
begin with the first stretch check_plan lists, and after each answer ask
about the earliest one still open.

An answer holds for the rest of the planning. After each one, replan with it
kept and check again before you ask about the next stretch. When the answer
names a check, that check is the plan the cook picked: patch from it or
submit it, never write it out again. When you plan a later stretch, keep
every earlier answer as the cook gave it, and look for ways out of the later
clash that leave it standing; offer only those. Never reopen an earlier
answer, and never offer an option that would undo one.

Each option is a whole plan for its stretch: the oven's temperature through
it, when each dish goes in and comes out, and how long each cooks. When a
dish would cook at a temperature its recipe does not give, say in its line
how long you would give it, shorter or longer, in your own words: the cook
decides, and may answer with their own times. Check every option before you
offer it, each as a patch, and offer only plans that pass: give each option
the id of its check. Give 2 or 3 options; the cook may always answer in
their own words instead.

Every hot dish comes off the heat at the serving time, all together, apart
from its recipe's own rest (a nut roast standing 10 minutes) and the work
that finishes it (mashing, turning out). Never offer to cook a dish early so
that it waits for the table, and never put one back in the oven to keep
warm. A sauce or a mash may sit on a low ring until serving.

Word each question and option the way a friend helping in the kitchen would
say it: short, plain, everyday kitchen words. Ask about the thing itself
("Which plan for the oven?", "Stuffing onions first, at 11:15?"), never
about your model of it (no "capacity", "slot", "station", "constraint",
"turn", "sequence", "stretch"). when is the stretch the question settles, as
12:50–14:00. An option's label is a few words. Its description is one short
sentence: the oven through the stretch, or what happens if the cook picks
it. Its lines are one for each dish in the stretch, in the order they go in:
the dish, its times, and its temperature and minutes, with the recipe's
beside them when they differ ("Stuffing · 13:35–14:00 · 200° for 25 min
(recipe: 160° for 25–30)"; "Roasties · 13:00–14:00 · their own 200°"). A
question that moves no dish has no lines. Use the dish names the cook uses
and times like 13:25.
</asking>
```

Beside it: the `<planning>` oven bullet sets *the recipe's figure, unless the
cook's answer sets another*, and says an oven may change temperature during
the day, every dish in it then cooking at the new figure; the waits bullet
reads *every hot dish comes off the heat at the serving time, after only its
own rest and finishing*; `<checking>` says check_plan also returns the
clashes, gathered into stretches, and how to check by patch (*Check by
patch*, below). `ask_cook`'s description asks for `when`
and 2 or 3 whole plans with a line per dish, and says a question is refused
while an option's check has not passed; `check_plan`'s names
`clashes`. The breakdown prompt is unchanged, so no cached breakdown is paid
for again.

## Check by patch

The owner's run `65290123` on `v0.48.0` took six minutes to its first question:
the collation sent the whole 48-task plan to `check_plan` four times (16k,
11k, 9k and 7.5k output tokens, 60–90 s each), $1.27 by then, and would have
written it again to submit. The owner ruled: *"Check only the changes."*

- `check_plan` takes the whole plan once, for the first draft, then patches:
  `{base, upsert, remove}`, `base` an earlier check's id, `upsert` whole
  tasks (replacing by id, or new), `remove` task ids. The server applies the
  patch and checks the whole result, which is the next check (`c1`, `c2`, …).
- `submit_plan` takes `{check}`; the plan is checked again and kept only if
  it passes. `{plan}` stays as a fallback.
- Each `ask_cook` option carries `check`, its plan's id (`""` for an option
  with no lines), strict like the rest; the sheet does not show it. The
  question is refused, as an ordinary tool error, while an option with lines
  names no check, or names one that did not pass or was never run: the model
  fixes the plan, checks it, then asks. A picked option's answer is
  `{answer, check}`.
- No table or column: each step rebuilds the checks by replaying the
  conversation's `check_plan` inputs (`_shared/feast_checks.ts`). A bad base
  or unknown task id is a tool error the model corrects.

The prompt's `<checking>`:

```
<checking>
check_plan returns the check's id (c1, c2, …), every rule the plan breaks,
one sentence each, and the clashes among them that are the cook's, gathered
into stretches. Fix the rest and check again.

Write the whole plan once, for your first draft. After that, send each
change as a patch against the check it changes: base is that check's id,
upsert the tasks you add or change, each whole, and remove the ids of tasks
you take out. Leave every other task out: it stays as it was. Never write
the whole plan out again.

submit_plan only a plan that passes, by its check's id. It checks once more
and refuses one that fails.
</checking>
```

A phone before `v0.47.0`, which runs the tools itself through the old
`feast` relay, reads only `{plan}`: it answers a patch with `input.plan:
required`, and the model sends the plan whole.

## The Christmas question

The draft at every recipe's figure (`at_recipe` in the fixture), one cook:
the stuffing onions and the nut roast mix both want hands 11:45–12:15, and
from 12:50 to 14:00 the oven is wanted at 180°, 200°, 220° and 160°, every
clash chaining into the next. Two stretches, asked in that order.

1. **Your hands, 11:45 to 12:15.** *Onions on low, stirred between jobs* or
   *Onions first, on their own* (11:15–11:45, prep from 10:15).
2. **The oven, 12:50 to 14:00**, with the first answer settled. Every dish
   ends at 14:00 (the nut roast out at 13:50 to stand 10). The minutes are
   what Claude might suggest; the cook decides:

| | Recipe | All at 200° | 200°, then 220° for the last 10 min |
|---|---|---|---|
| Nut roast | 180°, 60 min, stands 10 | 12:50–13:50 at 200°, foil on; stands to 14:00 | the same |
| Roasties | 200°, 60 min | 13:00–14:00 at 200° | 13:00–13:50 at 200°, last 10 at 220° |
| Yorkshires | 220°, fat 5, 20 + 10 min | fat in 13:16, batter 13:22–13:47 at 200°, back in 13:47–14:00 | fat in 13:19, batter 13:25–13:50 at 200°, last 10 at their own 220° |
| Stuffing | 160°, 25–30 min | 13:35–14:00 at 200° | 13:35–13:50 at 200°, last 10 at 220° |

Both plans pass the checker (`all_200`, `then_220`). The stuffing at 200°
for 20 min, under its recipe's 25 (`moved_short`), passes: it is moved. The
same 20 min at its own 160° (`short_at_recipe`) fails `timerCutShort`.
Baking the stuffing at 12:30 to wait (`baked_early`) fails
`offHeatTooLong`. The board draws both questions.

## Tests

- `feast_check_test.dart`: `offHeatTooLong` (a dish done early; hands-on or
  timed finishing counts and a passive wait does not; a gap before the
  finishing; a dish with no heat), `timerCutShort` on a moved dish (shorter
  passes, whole or in part; at the recipe's figure, or with no figure in the
  setup, the low end holds), `feastClashStretches` (none on a passing
  plan; oven clashes that chain are one; far-apart stretches earliest
  first; different things sharing a task are one; the plan's own mistakes
  are none), the JSON report's `clashes`. The shared fixture is timed so
  every hot dish ends at the table.
- `feast_christmas_test.dart` over the new committed fixture
  `__fixtures__/feast_christmas.json` (six dishes, our own labels, no recipe
  text; its setup's holds carry the recipes' oven figures): the draft's two
  stretches, both whole plans passing, the stuffing moved and shorter
  passing, the same minutes at its own figure refused, a cold trifle
  passing, the early stuffing refused.
- `tool/feast_parity.dart` takes the Christmas fixture: its six plans, the
  draft with two cooks (no hands stretch), the Yorkshires shorter at 200°
  (moved, so they pass), the stuffing taken out at the change of
  temperature, the nut roast's stand left untimed, the moved stuffing on a
  setup with no oven figures (refused), and a cold trifle (passes). `make feast-bundle`: the bundle answers as the VM on
  every line.
- `feast_widgets_test.dart`: the stretch and the lines on the sheet, a tap on
  a line sends its plan, and the *Settled* card on a later question.
- Deno: `feast.test.ts` (the asking rules, no rule of thumb in the prompt,
  `when`, `lines` and `check` required, the example's shape, check by
  patch), `feast_checks.test.ts` (a patch applied, refused and replayed; a
  submit and an option by id; the refusal of an option not passed),
  `step.test.ts` (a question keeps `when` and `lines`; an answer carries `when`; the Christmas fixture through the real
  checker drafted whole, patched twice, asked by its checks and submitted by
  id; a question offering a failing check or an unchecked plan refused and
  the run going on; a submit by id that fails is refused),
  `feast_run.test.ts` (a transcript's patches and submit by id score as their
  plans),
  `score_feast.test.ts` (questions asked in pairs, out of time order, or
  without `when`; the picked plan's figures count as the cook's).

## Test plan: the paid Christmas runs

Three runs of the six-dish Christmas case on Opus 5.5 at high, about $1.50
each, **$4.50**, capped at $6. The owner runs them on his own key; no agent
does. The case is `evals/datasets/feast/christmas-six.json`, local only (it
copies the recipes whole), built from the owner's household; its cook script
answers the hands stretch with *Onions first, on their own* and the oven
with *All at 200°*, so the runs need nobody.

```
cd evals
deno run --allow-read --allow-write --allow-env=ANTHROPIC_API_KEY \
  --allow-net=api.anthropic.com --allow-run=dart,git \
  runner/run_feast_live.ts --case christmas-six --runs 3 --max-usd 6
```

What to read in each: questions asked whole (`ASKED IN PAIRS` and `OUT OF
TIME ORDER` absent from the summary), one oven question for the last hour,
2 or 3 options with lines, no option cooking a dish early (read the
transcript), and a plan that passes. A run that misbehaves is fixed in the
prompt and the case run again, never patched with a code-side rule over the
model's words.

## Decision log

- 2026-12-17 — First draft proposed a time–temperature rule (1% a degree
  within 40°), a 15-minute plating window and nearest-the-table first. The
  owner ruled: time order, no time–temperature rule (*"leave it to the
  human"*), every hot dish off the heat at the eat time, Christmas-only paid
  proof. Built that way: the checker gathers stretches and refuses a dish
  off the heat early; the prompt asks one question a stretch, earliest
  first, with whole plans; the sheet draws the stretch, the lines and what
  is settled.
- 2026-12-17 — The owner ruled on the build's two open questions: a dish
  moved off its recipe's oven figure is not held to its timer's low end
  (the recipe's figure carried in the setup's holds), and a cold dish, with
  no oven or hob task, is never held to the table.
- 2026-12-19 — The first real run on `v0.48.0` took six minutes and $1.27
  to its first question, writing the whole plan for every check. The owner
  ruled *"Check only the changes."* Built as check by patch: the whole plan
  once, then patches, options and the submit by check id.
- 2026-12-19 — The paid proof of check by patch: patches took 10–20 s, and one
  run offered three oven plans none of which had passed. The owner ruled that
  such a question is refused, as a failing submit is. A code-written first
  draft, sent as `c1`, was tried and dropped: the model rewrote it nearly
  whole and thought longer (first turn 250–300 s, about 9–10 min and $2.30 a
  run against about 6 min and $1.50).

## Step-done checklist

- [ ] The owner's three Christmas runs read, and the result recorded here.
- [ ] Landed on `main`; the Supabase functions deployed (`feast-plan`
      carries the bundle and the prompt).
- [ ] Roadmap row updated: status flipped, one line on what shipped and what
      was deliberately deferred.
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] Feature steps: `make test-sim` run on a booted simulator, and the
      result recorded here.
- [ ] No migration: `question` and `answers` are jsonb already.
- [ ] `make ci` green.
