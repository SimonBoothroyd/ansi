# Feature: feast

**Plan:** [0070 — Feast](../../../../docs/exec-plans/active/0070-feast.md).

Several recipes on one Week meal, cooked from one plan for the day: the prep
first, then every step in a human order on clock times, sharing one oven and
one hob between however many cooks there are, all landing on the table at the
serving time. An agent writes the plan and the app checks it. **Only the
domain exists so far**: no agent, no screen, nothing stored.

## Layout

```
feast/
  domain/            PURE DART
    feast_clock.dart   minutes since the day's midnight ⇄ "13:30"
    feast_json.dart    strict readers: a bad field throws naming its path
    feast_setup.dart   FeastSetup — the kitchen (ovens and their shelves,
                       hob rings), the cooks, the dishes, the serving time,
                       and the recipe work every plan must cover
    feast_plan.dart    FeastPlan · FeastTask (hands or passive, a start and a
                       length, a cook, a station, what it waits on, how long
                       its result holds, the recipe work it covers, its timer)
                       · nudged()
    feast_check.dart   checkFeast() — every rule, one message each ·
                       feastCheckReport() — the command's whole job
app/tool/feast_check.dart   the checker as a command, for the eval
```

## The model plans; the app checks

The setup comes from the app and the cook, never from the model, and a plan
is held to it by `checkFeast`. Each broken rule is a short message in clock
times and the tasks' own words, e.g. *The oven is at 180°C for "Roast cooks"
(Roast) and 220°C for "Yorkshires bake" (Yorkshires) at 13:20. An oven has one
temperature.* The rules:

- every id is unique, every dish has a task, and every reference (dish,
  cook, waited-on task, oven, shelf, ring) is one the setup has
- the waits never go round in a circle
- nothing starts before the day's midnight (everything is cooked on the day)
- everything is done by the serving time
- a task starts after everything it waits on has finished
- a result waits no longer than it holds: for whatever follows it, or for
  the table when nothing does
- an oven has one temperature at a time
- one shelf or ring holds one thing at a time
- a cook has one hands-on task at a time (a passive task takes nobody's
  hands)
- every piece of recipe work the setup names (`step:…`, `timer:…`,
  `line:…`) is covered by some task

A plan is JSON in the model's own terms: clock times as `"13:30"`, lengths in
whole minutes, stations as `{"oven": "main", "shelf": 1, "temp_c": 200}` or
`{"hob": 2}`. Keys a reader does not know are ignored.

## Nudge

`FeastPlan.nudged(minutes, started:)` slides every task that has not started
by the nudge, later or earlier. A started task stays where it is. Nothing is
replanned: a clash the shift causes is what `checkFeast` reports.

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
one field at a time.
