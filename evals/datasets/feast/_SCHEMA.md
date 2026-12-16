# Feast cases — the contract

A feast case is one meal as the app would send it to the Feast agent (exec plan
0070): every recipe on it, scaled to the servings it is cooked at, with its
lines, their notes and its method tokens, plus the **setup** the checker
(`app/tool/feast_check.dart`) holds a plan to, the **facts** a scorer may check
and the **cook script** that answers the agent's questions about clashes.

**The cases are local only.** A case copies the owner's recipes whole, and some
of them come from books and sites, so `datasets/feast/*.json` is gitignored.
What is tracked is this contract, the exporter that builds a case from a
household's rows (`runner/build_feast_case.ts`), the shared code
(`runner/feast_case.ts`) and the validity test (`runner/feast_case.test.ts`),
which checks every local case and skips, saying so, where there is none.

## Building one

```
cd evals
deno run --allow-run=supabase --allow-read --allow-write \
  runner/build_feast_case.ts --household <uuid> --id <case> \
  --title "<meal>" --day <yyyy-mm-dd> \
  [--set-by <recipe uuid> | --servings <n>] \
  [--serve-at <hh:mm>] [--kitchen '<json>'] [--cooks <n>] \
  <recipe uuid>...
```

It reads the linked cloud project **read-only** (`supabase db query --remote
--read-only`), scoped to the household and to live rows, with the share page's
query (`supabase/functions/share-recipe/payload.ts`) trimmed to what a cook
plans from. It writes `datasets/feast/<case>.json`. A new case needs the setup's
own part: `--serve-at` (the feast's time to eat), `--kitchen` (the home's,
`{"ovens": [{"id": "oven", "name": "the oven", "shelves": 2}], "hob_rings": 4}`)
and `--cooks` (the feast's count, `2`). Rebuilding after a recipe edit keeps
what was written by hand (`rulings`, `facts`, `cook_script` and the setup,
unless a flag gives it anew; an old file's named cooks become their count); the
validity test then names any fact whose step has gone.

## The file

```jsonc
{
  "id": "christmas",                   // the file is <id>.json
  "title": "Christmas Day · Dinner",
  "day": "2026-12-25",                 // the day it is cooked; nothing before it
  "rulings": ["…"],                    // the owner's rulings this case encodes
  "servings": { "set_by": "nut-roast", "target": 6 },
  "recipes": [ /* below */ ],
  "setup": { /* FeastSetup JSON, whole, below */ },
  "facts": [ /* below */ ],
  "cook_script": []
}
```

### Servings

Every dish is cooked at `servings.target`. When `set_by` names a dish, that dish
is made whole (scale 1) and its own servings are the target: *make the nut
roast full, then scale the rest to match so the leftovers are whole portions*.
`set_by` is `null` when the target was given outright (`--servings`).

### Recipes

```jsonc
{
  "dish": "nut-roast",                 // the title, slugged: the setup's dish id
  "recipe_id": "<uuid>",
  "title": "Nut Roast",
  "servings_base": 6,                  // the recipe's own servings
  "servings": 6,                       // what it is cooked at (= servings.target)
  "scale": 1,                          // servings / servings_base, to 4 places
  "groups": [{ "name": null, "lines": [{
    "id": "<line uuid>",
    "ingredient": "Onion",
    "quantity_base": 1,                // as the recipe says it
    "quantity": 1,                     // × scale; null and pinch/dash/handful/to_taste stay put
    "unit": "piece",                   // a units.dart id
    "measure": "onion, small",         // the measure or recipe-measure label, if any
    "note": "finely chopped",
    "optional": false,
    "note_is_work": true               // the rule below
  }]}],
  "steps": [{
    "key": "nut-roast.2",              // <dish>.<step number from 1>
    "text": "Heat the olive oil and …",// the tokens read as words: chips by label, timers as the page prints them
    "tokens": [                        // recipe.steps as stored, timers keyed
      { "t": "text", "s": "Heat the " },
      { "t": "ref", "refs": ["<line uuid>"], "label": "olive oil", "mention": "new" },
      { "t": "timer", "key": "nut-roast.3.1", "low_seconds": 3600, "high_seconds": 3600 },
      { "t": "amount", "text": "…", "qty": 1, "qty_scaled": 1.5 }
    ]
  }]
}
```

A step's chips name its own lines by id, and `text` reads a chip as its label
alone: the line carries the scaled amount. A step amount
token (`amount`) keeps the words as written at the recipe's own servings and
adds `qty_scaled`. Numbers in the prose (*divide into 12 balls*) are the
recipe's own servings: the agent scales them.

### Source refs

A plan's task covers recipe work by naming it in `sources`:

- `step:<dish>.<n>`: the n-th step of a dish, counted from 1.
- `timer:<dish>.<n>.<m>`: the m-th timer token in that step, counted from 1.
- `line:<line uuid>`: a line whose note is work.

### The setup

`setup` is the JSON `FeastSetup.fromJson` reads, unchanged: `serve_at`,
`kitchen {ovens [{id, name, shelves}], hob_rings}`, `cooks` (a count, 1 to 4),
`dishes [{id, title}]`, `required_sources` and `timers` (every timer token's
range by its key, `{"nut-roast.3.1": {"low_seconds": 3600, "high_seconds":
3600}}`, so the checker can refuse a timer cut short). `feast_check.dart` takes
`{"setup": <this>, "plan": …}`. A case carries no `holds`: a run's helper adds
them from that run's own breakdowns (`runner/FEAST.md`).

**The setup is whole**, as the app sends it in the collation's first turn: the
time to eat and how many are cooking from the feast, the kitchen from the home.
The agent never asks about them (its `ask_cook` has no topic for them), so the
case must hold them: `serve_at` a 24-hour clock time, at least one oven with an
id of its own and one shelf or more, `hob_rings` 0 or more, and `cooks` a whole
number from 1 to 4. Nobody is named: the count's one use is the cap, never more
hands-on tasks at once than cooks, and no plan task carries a cook. The first
turn carries `serve_at`, `kitchen`, `cooks`, `dishes` and `required_sources`
(`runner/feast_run.ts`'s `collateSetup`); `timers` and `holds` stay with the
checker. The validity test refuses a setup that is not whole, and a case that
still carries `setup_unknowns` from before the setup came whole.

`required_sources` is every step, every timer, and every line whose note is
work. The exporter writes it and `timers`; the validity test rebuilds both from
the recipes and fails on any difference.

### What counts as work in a note

A line's note is work when it says something is done to the ingredient before
it goes in, which a plan has to find time for. The rule, in
`runner/feast_case.ts` (`noteWork`):

1. A note starting `or …` offers a swap (*or use tamari for gluten free*): not
   work.
2. A `to_taste` line is seasoning, done in the step that seasons: its note
   (*freshly ground*) is not work.
3. Otherwise the note is work when it holds one of these words, whole:
   beaten, blanched, boiled, chopped, cooked, cored, crushed, cubed, cut,
   deseeded, diced, drained, fried, grated, ground, halved, julienned, mashed,
   melted, minced, peeled, pitted, quartered, rinsed, roasted, sautéed,
   shredded, sifted, sliced, soaked, softened, steamed, toasted, torn, trimmed,
   whisked, zested.

Everything else is not work: a descriptor (*fresh*, *large*), an amount (*3 ml
per muffin tin*, *with 150 ml of water*) or a purpose (*for greasing tin*). A
note that names work a step also does (*beaten* when a step says *beat the
egg*) still counts: one task can cover both refs.

### Facts

```jsonc
{ "id": "yorkshires-fat-smoking-hot", "dish": "yorkshire-puddings",
  "sources": ["timer:yorkshire-puddings.5.1", "step:yorkshire-puddings.6"],
  "says": "The fat heats in the tins for 5 minutes, until smoking hot, before the batter goes in." }
```

A fact is something a recipe itself states, that a good plan keeps: an oven
temperature, an order (*fry the onions before the mix*), a rest, a hold. Every
fact cites the steps, timers or lines it is read from, and nothing else goes
in: not cooking lore, not what the owner usually does. A fact the owner adds
in a ruling cites the recipe work it is about and says it is his.
`runner/score_feast.ts` checks a plan against a fact that carries a `check`;
one without is reported as not scored, since it needs a judge. "Covering" means
the plan's tasks whose sources name one of the fact's sources.

| `check.kind`            | passes when                                                      |
| ----------------------- | ---------------------------------------------------------------- |
| `oven_temp`             | every oven task covering it is at `temp_c` (or in `min_c`–`max_c`) |
| `order`                 | tasks covering `first` (and not `then`) end before those covering `then` (and not `first`) start |
| `timer`                 | each timer it cites is covered by a task at least the timer's low end long |
| `starts_before_serving` | the first task covering it starts `min_minutes` or more before serving |
| `ends_before_serving`   | the last task covering it ends `within_minutes` or less before serving |
| `label`                 | some task covering it says `includes` (a scaled count)          |

An `oven_temp` figure is the recipe's own figure (its fan figure when it gives
two): the agent never converts between fan and conventional. A plan's oven
figure outside it is exempt only when the cook's answers name that
temperature (*All at 200°C* exempts 200); any other is the agent's own call
and fails the fact.

### The cook script

```jsonc
{ "topic": "oven",
  "answer": "Nut roast and roasties in together at 200°C, then up to 240°C for the sprouts.",
  "stand_in": true }
```

Scripted answers to the agent's questions, matched by `ask_cook`'s topic, a
clash: `oven` (temperatures and shelves), `timing` (a dish waiting longer than
it holds), `hands` (more hands-on work at once than cooks) or `other`. A topic's
entries answer its first, second, … question in order, the last repeating; a
question on a topic with no entry takes the `any` entries the same way; with
neither, it goes to a person. An answer is words only: it carries no `setup`,
which the case already holds whole. `stand_in` marks an answer an agent wrote in
the owner's absence, for him to keep or veto.

**A scripted answer is the cook's own choice, and never hands the decision
back to the agent.** The cook decides every clash, so an answer about the oven
or the timing settles it in words that name the temperatures ("Nut roast and
roasties in together at 200°C; when the nut roast comes out, turn it up to
240°C for the sprouts"), and the `any` fallback picks (*The first option.*)
rather than delegating (*go with the option you would recommend*). The case
check refuses an answer that delegates (`HANDS_IT_BACK` in
`runner/feast_case.ts`).

**The Christmas script is the owner's own answer to the oven clash**, from the
first live run, and its setup is his answers there to the kitchen, the cooks
(two) and the time to eat. Nothing was guessed ahead of him: a question the script does not cover
still goes to him. The smaller cases carry stand-in setups and scripts so they
can be re-run without him (`runner/FEAST.md`).
