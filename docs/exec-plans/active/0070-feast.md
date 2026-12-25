# Exec plan: Feast — several recipes, one kitchen, one timeline

- **Status:** active — slices 1–7 shipped as `v0.45.0`: the domain and the checker; prompts, tools, cases, scorer and subscription runs; the `feast` function (Opus 5.5 at high, 15 turns) and the paid-check runner; the breakdown and its synced cache; the feast, its form and Week row, the home's kitchen and planning to a saved plan; the timeline (a lane per dish on a tablet, one column on a phone), with cooks a count, never names; and live cooking (ticks, *Nudge*, the plan's timers starting themselves, *start by* prompts, the Now card and *After that*). Migrations 0064–0068 and the streams deployed with it. Slices 8 and 9 shipped as `v0.46.0` (migrations 0069–0070, `feast-plan` and `feast-ring` deployed with it): the planning loop runs on the server (`feast-plan`) and the phone asks and reads; a feast's timers, its question and its outcome reach every device of the home by push (`feast-ring` and `_shared/push.ts`), with the owner's steps in `docs/cloud-setup.md` §3e and §3f. Not yet seen ringing on a real phone
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-13

## Goal

A meal on the Week that holds several recipes (Christmas Day · Dinner: vegan
roast, Yorkshire puddings, stuffing, roasties, sprouts, gravy) can be turned
into **one cooking plan for the day**: the prep first, grouped by task
across dishes, then every step in a human order, on clock times, sharing one
oven and one hob between however many cooks there are, and landing
everything on the table at the serving time. An agent writes the plan, and
asks the cook whenever a trade-off is theirs to make, such as one oven and
three temperatures. The app checks the plan and draws it as a timeline you
cook from: a tablet propped on the counter, or a phone.

## Rulings so far

From the planning conversation and the first runs.

- **The agent does the synthesis.** A recipe step often holds several jobs
  that can be split and reordered across dishes, and a line's note is work
  too (*chopped*, *lentils, cooked*, *parsnips, boiled and mashed*). Turning
  that into one plan is a model's job (Opus, with thinking), not a
  scheduler's. *"We should do programmatic things where it makes sense, but
  I imagine an opus agent with thinking mode could do synthesis."*
- **The model plans; the app checks.** This mirrors Ask's *the model points;
  the app counts*. The rules a plan must keep are pure Dart (see *The
  checker*). A plan that breaks one goes back to the agent with the reasons,
  and the cook never sees a plan that fails.
- **Each recipe's breakdown is cached, not stored on the recipe.** It is
  keyed on a hash of what it was read from, so an edited recipe simply
  misses the cache. *"Recipes can be edited, and a cache seems the cleaner
  pattern than unneeded repetitive annotation."*
- **Everything happens on the day.** Prep comes first, but the agent never
  suggests doing anything the night before. *"I'd assume the person is
  making this all in one day, so prep could be done night before, but agent
  shouldn't make suggestions to."*
- **Dry prep first, always.** Dry prep is getting the ingredients ready:
  measuring and weighing; cutting, chopping, slicing and dicing; peeling,
  grating, crushing and grinding; beating an egg a note asks for; greasing
  or lining a tin. All of it is done before any heat goes on, and the feast
  never asks. *"I kind of like doing all dry prep first, so then I'm not
  'up against the clock' when things are boiling."* Making a component is
  not dry prep: a batter, a mix, a dough, a sauce or a dressing, and any
  assembling or combining, is made when it makes sense for its dish, which
  the agent times. *"dry prep is measuring, cutting, peeling, weighing etc
  and getting things ready... not making all components as well unless it
  makes sense to."* The time it costs is accepted. Prep that needs
  something cooked or chilled first comes when that is ready, and an empty
  oven warming up is not heat.
- **What counts as cooking.** An oven job with a timer, or one that covers
  recipe lines, is cooking. Only a bare oven job with neither is a warm-up
  or a preheat. A dish that goes straight in on its timer is not an empty
  oven warming, so the timeline's *first pan on* and the checker's dry prep
  both start from it. The rule also keeps the old condition that a warm-up
  waits on nothing, since a job that waits on something is what went in
  after it (*Roast cooks*, after *Roast in*, with neither a timer nor a
  line).
- **The cook comes in through questions with options.** The agent asks one
  question at a time, with 2–4 options and an *Other* field for free text,
  the way Claude Code asks. Tapping an option answers it; *Other* is typed
  and sent. *"I imagine this working quite like when you
  interactively ask me questions — give options with any free form 'other'
  field."*
- **The target is the whole feature, for Christmas Day 2026.**
- **A feast is something you make.** *new feast* at the end of a Week day's
  *add a meal* line opens *New feast*: a name (*Christmas dinner*), the
  slot, when to eat, who's eating (and how many guests), how many are
  cooking, and the dishes, added through the meal picker, and *Scale to*. Its button, *Plan the feast*, saves the feast and goes
  straight into planning, with no stop on the Week between. An ordinary
  dinner of several recipes stays an ordinary meal. Servings and shopping
  still come from the Week: each dish is a meal.
- **Edit is the same form, filled in, and its button follows the change.**
  The feast row's avatars open it, as they open a meal's sheet. A change
  the plan depends on (dishes, guests, who's eating, the cooks, *Scale to*,
  the time) turns the button into **Plan again**, which saves and goes
  straight into planning (*"why do we have 'save' - doesn't this need to
  be replan?"*). Any other change (the name, the slot) leaves it **Done**,
  which saves and closes. A feast never planned reads *Plan the feast*. It
  holds *Delete the feast* (the Week's undo toast).
- **Cooks are a number, never names.** Everyone works from the one plan,
  mostly on the shared tablet, and only the timers follow people to their
  own devices: *"in general we'll all be working from the same ipad
  (except for timers), and so people swapping back and forth will be
  annoying. also it's probably easy for people to coordinate in the
  kitchen"*. The form asks only how many are cooking, a count from 1 to 4
  that starts at 1 (*"you can ask how many cooks specifically just for
  this"*), and its one use is the cap: the plan never has more hands-on
  jobs going at once than there are cooks. Nobody is named, no task
  carries a cook, and nothing on the timeline is per cook: no lane, no
  switch, no Now card each. Built (migration 0067); the Now card is slice
  7.
- **Tablet: a lane per dish, and only dishes. Phone: now and next.** On
  the canvas these are frames A and C (see *The look*). On the tablet
  every task of a dish sits in that dish's lane, in its colour: in the
  oven, on the hob, resting, or in your hands. There are no lanes for the
  oven's places or the hob's rings (*"Why do we have both oven and dish
  lanes .... Just dish lanes is fine otherwise we repeat a lot?"*), so the
  dish lanes have the room for words: about 147 px each for five dishes in
  landscape, 120 to 150 in portrait. A hands-on job reads as a solid block,
  something cooking as an outlined tint with its bell, and either says
  where it is in kitchen words (*Oven · top shelf*, *Hob · ring 1*). The
  oven keeps only its temperature strip beside the clock, with its
  dashed line and pill across every lane at each change. A hands-on job
  while its dish cooks sits over the cooking block's right side; two
  hands-on jobs of one dish at once split the lane in two. A hands-on job
  over its dish's cooking always has room for two lines of words, even when
  that makes it look longer than it lasts: the owner chose that over its
  words ending in `…`. Built. The phone shows
  the whole plan in one column, jobs at the same time side by side. The
  owner's caveat on A: *"it does look a bit calendar app like... Maybe some
  softening or more text? But maybe not. I guess it is what it is, a
  planner."* The look should be fun, not *"a corpo PM tool"*.
- **Nudge always shifts and never replans.** When the cooks fall behind or
  get ahead, everything not yet started slides by the nudge. A nudge never
  calls the agent, so it works offline and does exactly what it says.
- **A running timer stays put.** A nudge moves only tasks that have not
  started. What is already in the oven or on the hob is a fact, and a clash
  the shift causes shows in amber.
- **The kitchen belongs to the home** (ADR-0020), not to a feast. It is
  set on Account → the home card → Kitchen (`/account/kitchen`), a card
  per oven with its shelves and how many baking sheets fit on a shelf, and
  the hob rings counted by size (small, medium, large), each a `−`/`+` row.
  Planning asks for it only while the home has none, with the same oven
  cards in a sheet, before
  any recipe is read. The agent never asks about the kitchen; it always
  arrives in the setup. The feast holds the time to eat.
- **Frame A is built as drawn.** No softening pass before Christmas.
- **The agent runs on the API; measurements choose the model.** Feast runs
  in the app on the household's key, as Ask does. The cost worried the owner
  most (*"with opus how expensive would this be??"*), so the model, the
  effort and the cap on turns are chosen from numbers, not guessed: *"Can we
  aim to do on the api, but eval it using subagents (I.e. my subscription)
  so we get actual numbers and make an informed decision?"* See *The eval*.
  An MCP door, where the owner plans in Claude on his subscription, was
  weighed. It stays a possible later door over the same tools.
- **The owner answers the cook's questions in the first eval runs.** In the
  subscription runs the owner, live, answers the agent's questions, starting
  with the Christmas case. Scripted answers come later, written from what he
  chose, so the runs can be repeated.
- **Scale to: the number eating, or one dish's recipe.** For Christmas the
  nut roast is made at its own full recipe, and every other dish scales to
  the nut roast's servings, so the leftovers come in whole portions. *"I'd
  normally want to make a nut roast full, then scale up the rest to match
  so I have complete leftovers."* On the form it is one plain control,
  **Scale to**: *Everyone eating (4)*, or a dish listed with what its
  recipe serves (*Nut Roast (serves 6)*), with the result said under it
  (*Every dish is made for 6, so 2 portions are left over*). The servings are fixed before
  breakdown, so each recipe's breakdown (and its cache key) uses the scaled
  amounts.
- **The cook decides every clash.** One oven at two temperatures, a dish
  waiting longer than it holds, more hands-on work than hands: the agent
  asks each time, with the ways out as options, and never settles one
  itself.
- **A timer is never cut short.** The checker rejects a plan whose task
  covering a `timer` token is shorter than the timer's low end.
- **The agent asks only about real clashes.** The feast gives it when to
  eat, how many are cooking and what to scale to; the home gives the
  kitchen. What's left is the clashes (*The cook decides every clash*).
- **The oven is set to the recipe's figure.** The agent never converts
  between fan and conventional and never asks which an oven is; a recipe
  that gives both is read at its fan figure. *"If the recipe says something
  I set it. We should go in with this mentality (maybe assuming everything
  is already fan)."*
- **The Christmas menu is five dishes:** Nut Roast, Yorkshire Puddings,
  Sage & Onion Stuffing, Roasties, and Easy Vegan Gravy.
- **The real Christmas recipes are imported first.** They are not in Ansi
  in Ansi, and the case is read from each recipe's share link: the page
  embeds the recipe's own rows (lines with notes, method tokens, timers).
  The case is built from them, never from stand-ins.
- **The plan has its own table, `feast_plan`, synced to the household.** It
  is linked to the feast: one plan per feast, replaced when the cook plans
  again. Ticks and nudges have small tables of their own (`feast_tick`,
  `feast_nudge`), so two phones never overwrite each other's.
- **The feast plans the meal as the week has it.** A line the week has
  changed for this meal, such as a different amount, is what gets planned.
  A changed line therefore misses the breakdown cache, and is read afresh.
- **Leaving mid-plan picks up where it left off.** The conversation so far
  is kept on the device, so no answer is asked for twice and no finished
  turn is paid for twice.
- **Board first.** The slice 5 and 6 screens are signed off on the board
  (`docs/product-specs/board/feast.html`, proposed) before they are built.
- **A feast is one row on the Week, at a meal's size.** It sits under its
  slot like any meal, in the Week's own type and rhythm, and is marked
  only by a small amber Lucide `utensils` before its title (*"it doesn't
  need to be this big, and should also fit under a meal"*). No dishes
  (*"no dishes on the feast card!"*; they are on the form and in the
  plan), no time, no status. Its controls are a meal row's: the title
  opens the plan, the avatars open the form (Edit), and `−` takes the
  feast off with the undo toast. The title opens the timeline once there
  is a plan, carries on planning left part-way on this phone, and starts
  planning when there is none.
- **A feast counts as one meal.** The day's and the week's *n of m meals*
  and the Week menu's count read it once, however many dishes it has; the
  figures still total every dish. It counts toward *n* only when every dish
  of it is in the figures, so a feast with a dish left out reads *0 of 1
  meal* beside its figures and the dish is named on *left out:*, never a
  meal called counted whose figures are partial.
- **Copying a week copies a feast as a feast.** *Copy last week* brings
  the feast row (its name, slot, time to eat, eaters, guests, cooks and
  *Scale to*) and its dishes, pointing at the copy. Its plan stays behind,
  so the copy needs planning again. *Copied N meals* counts a feast once,
  and so does Ask's `meals_priced`.
- **The row's *plan again* is for changes made elsewhere.** A dish changed
  for this week (*edit for this week*) or a recipe edited since the plan
  puts an amber *plan again* mark where a meal row shows its cook marker;
  tapping it plans again. Changes on the form never show it, because the
  form's own button plans again. Until then the title opens the old plan.
- **A past feast only opens.** A feast on a day gone by has no planning;
  its title opens its plan, if it has one.
- **The words are a person's in a kitchen.** Every line is short and
  concrete, as someone would say it standing at the oven: *How many baking
  sheets fit on a shelf*, not *baking sheets it takes at once*. The owner:
  *"the language is also starting to sound AI slop again!!"* The agent's
  questions follow the same rule (see *Pass 2* in *The shape*).
- **No turns.** The cook never sees the word. When the agent stops at its
  limit, the screen says *Not quite there*, lists what still clashes, says
  *Spent so far* on the household's key, and offers **Keep planning** (the
  same conversation carries on with the same room again, any number of
  times, this screen and the total coming back each time) and **Start
  over** (from the beginning; the recipes are not read again). *Use it as
  it is* saves the plan with its clashes in amber, and is offered only
  because the clashes are listed. What a plan cost shows on *Ready* and
  *Not quite there*, nowhere else.
- **Tap a task to tick it off**, as a step is ticked on the recipe page: it
  is ruled through and greyed, and a second tap undoes it. Unlike the
  recipe page's, a feast's ticks are kept and sync (slice 7). A tick moves
  the Now card on to the next job and says how far ahead it finished;
  only a nudge moves the plan.
- **The timers panel is called Timers.**
- **A feast's timers ring on every device, by push** (slice 8): *"I think
  whoever is signed into the app, all their devices"*. Every device of
  everyone signed in to the feast's home rings, the tablet too. *Ring on
  this phone* starts on, and turning it off quiets that one device only. The phones ring whether Ansi is open or not (see
  *Push*).
- **The timeline uses only what the plan uses.** A lane for each dish,
  and none for the kitchen's places.
- **A timer with no station** (cooling, resting, standing) sits in its
  dish's lane like any other, saying no place. In the Timers list it has
  an hourglass (Lucide `hourglass`) in place of the dish's dot, and still
  rings.
- **On the tablet the feast fills the screen**: the app's rail goes, and
  *‹ Week* is the way back.
- **Dish colours are safe for colour blindness** (*"the palette is not
  colorblind friendly"*): five hues, then patterns (see *The look*).
- **The Week's and Account's frames live in their own files.** The feast's
  row and its form (*New feast*, *Edit*) are drawn on `week.html`, the
  home's kitchen on `account.html`; `feast.html` holds the feast's own
  screens.

## The shape

```
Week meal ──recipes, scaled lines + notes, method tokens──▶ Feast sheet (phone)
                                                              │
   1. breakdown, per recipe  ──cache hit?──▶ (skip)           │
   2. collate: kitchen + cooks + serving time                 ▼
      `feast` function ──▶ Claude (Opus, thinking) ──tool calls──▶ run HERE
            ▲                                     ask_cook   → the question sheet
            └──────── until submit_plan passes ── check_plan → the Dart checker
                                                  submit_plan→ the checker, then save
```

- **Pass 1: breakdown (one recipe at a time, cached).** The recipe becomes
  *tasks*. Each task has:
  - an id
  - its words
  - a kind: hands-on, or passive (it cooks or waits)
  - a duration range (from the step's `timer` tokens wherever they exist)
  - what it holds: the oven and at what temperature, a hob ring, or nothing
  - what it depends on
  - what it came from: step keys and line-item ids
  - how long its result can wait (roast: 30 min under foil; Yorkshires:
    none)
  - whether it is dry prep (`prep`): true when it only gets ingredients or
    equipment ready, false when it makes or combines a component

  Line notes become tasks here. The cache key is the recipe's content (its
  lines, notes and method), its servings, the breakdown's schema version and
  the model pin. The cache is the household's `feast_breakdown` table,
  synced, so every phone and member reads a breakdown any of them paid for.
- **Pass 2: collation.** The first turn carries the setup whole: the
  kitchen (ovens, shelves, rings) from the home, the cooks (every one
  named) and the time to eat from the feast. The agent places the
  breakdowns against it. It gives every task a clock time and a lane, puts
  all the dry prep before any heat, groups like prep across dishes (*Peel:
  1.5 kg potatoes, 2 onions (1 stuffing, 1 gravy), 4 carrots*), and makes
  each component when it makes sense for its dish. It never asks about the
  setup. It calls `ask_cook` only for a real clash: the oven wanted at two
  temperatures, a dish that waits longer than it holds, more hands-on work
  than there are hands, or any other trade-off that is the cook's. The
  prompt's wording rule: each question and option is worded the way a
  friend helping in the kitchen would say it, in short, plain, everyday
  kitchen words, about the thing itself and never about the agent's model
  of it (no *capacity*, *slot*, *station*, *constraint*, *turn*,
  *sequence*). An option's label is a few words, and its description one
  short sentence on what happens if the cook picks it, with the cook's own
  dish names and times like 13:25.
- **The plan is saved for that meal** and synced, so both phones and the
  tablet see the same plan, the same ticks and the same nudges.

## The checker (pure Dart, `features/feast/domain/`)

- No oven is ever at two temperatures at once, and its shelves are never
  overfilled.
- A hob ring holds one thing at a time.
- Never more hands-on tasks at once than the feast has cooks
  (`tooManyHands`).
- Every task starts after the tasks it depends on have finished.
- Every task cites the recipe work it comes from (`taskUnsourced`): a task
  with no step, timer or line in its sources loses its link to its recipe,
  carries no hold, and is invisible to the eval's facts. The breakdown's
  schema asks for at least one source per task too, so the plan's tasks
  have one to keep.
- Every line note that names work, and every `timer` token, is covered by
  some task.
- A timer is never cut short: the tasks covering it run for at least its low
  end. The minutes counted are those in which one of them is running, so a
  gap between them or a zero-minute task adds nothing. The lengths come from
  the setup's `timers`; a setup without them has nothing to check.
- Nothing waits longer than its result holds. A hold is the recipe's: the
  setup's `holds` carries each breakdown task's hold by its id, with the refs
  it cites. A plan task keeping a breakdown task's id may hold no longer than
  it, and one with an id of its own (a merge, a split, a rename) no longer
  than the loosest breakdown task whose every ref it cites. A plan that
  lengthens or clears one is refused (`holdLoosened`), and its waits are held
  to the recipe's figure. Keyed by ref alone, the shortest hold would bind
  every job split from one step. A setup without `holds` goes by the plan's.
- Every dish is ready by the serving time.
- Nothing is scheduled before the day starts (no night before).
- Dry prep first: every prep task ends by the time the first heated task
  starts (`dryPrepAfterHeat`). A task citing only line notes the recipes
  count as work (*finely chopped*, *peeled*, *beaten*) is prep, whatever its
  breakdown says. Any other is prep when every breakdown task it covers is
  marked `prep`, matched as the holds are (by kept id, or by every ref it
  cites), so a merge of prep and a component is not. The setup's `holds`
  carries the mark beside each hold; a breakdown without it, or a setup
  without `holds`, reads as not prep, which leaves only the line notes. The
  rule holds a prep task that is hands-on at no station and waits only on
  other such tasks; one that waits on a heated, resting or chilling task,
  or on a component being made, comes after it. A heated task is any oven
  or hob task except a warm-up: a passive oven task that waits on nothing,
  has no timer and covers no recipe line (`FeastTask.isWarmUp`, which the
  timeline's *first pan on* reads too).

`check_plan` returns every violation as a sentence, and the agent fixes it.
The same rules run again after a nudge, which can break them: the timeline
then flags the clash in amber rather than replanning.

## The look

The canvas *Feast timeline — vertical Gantt explorations* (a private
claude.ai artifact, https://claude.ai/artifact/N8tyyG4tDSBpeUxG2cHUQn) holds
frames A, B and C. Frames A and C are drawn on the board's `feast.html`,
proposed, with the Christmas plan, beside the kitchen form, the wait,
the clash sheet, the outcomes and the pushed timers. The feast's frames on
the Week are on `week.html`; the home's kitchen is on `account.html`.

- **Time runs down the page.**
  - Tablet (A): one lane per dish, holding every task of that dish. The
    oven's temperature is a coloured strip beside the clock that turns
    from amber to red when it goes up.
  - Phone (C): the whole plan in one column, with
    the running timers as thin bars beside it.
- **Timers** are tinted bars that fill as they run, with a bell and the end
  time at the bottom. **Hands-on tasks** are solid blocks in the dish's
  colour. **Free time** is hatched, and says how long it is (*15 min free*).
  A dashed line with a pill marks a change of oven temperature, and a gold
  rule marks the serving time.
- **Dish colours.** Five hues from the Okabe–Ito set, in dish order: blue
  `#0072B2`, vermilion `#C25400`, mint `#7FD1B9`, yellow `#F0E442`,
  charcoal `#3A3A3A`. Three are dark with white text and two light with
  dark text, so lightness separates them as well as hue. Dishes 6–10 take
  the five again striped, 11–15 dotted; no sixth hue. Under the Machado
  (2009) simulations at full severity the closest pair stays at a
  CIEDE2000 difference of 25 or more for protanopia, deuteranopia and
  tritanopia (28 as seen); the board draws the simulated rows. Colour is
  never the only cue: every block names its task, every timer its dish,
  the phone's rails carry the dish's letter, the form names each dish
  beside its dot, and a dish key names each colour (the tablet's side
  column; the phone's Timers sheet).
- **Words on a dish's colour read at 4.5 to 1 or better** (WCAG AA for
  small text). On a solid they are the hue's white or dark ink at full
  strength, on a plate of the solid where a pattern would run under them.
  On a tint they are a darker ink of the hue's own, chosen to hold over the
  running fill and the pattern too.
- **A Now card for the kitchen** (slice 7): *8 minutes
  free*, then what is next, and at what
  time. A ticked task is ruled through and greyed, and the card moves on.
- Timers start from the plan and use the existing app-wide timers
  (`features/timers`, plan 0050), each labelled dish · task.

## The eval: subscription runs first, then a paid check

The cost and quality questions are answered before the in-app UI is built.

- **The checker as a command.** `app/tool/feast_check.dart` reads a plan as
  JSON and prints each violation. It is the same Dart as the app's checker,
  so the eval never keeps a second copy of the rules. It is built first,
  while the Christmas recipes go into Ansi.
- **The cases** (`evals/datasets/feast/`). Each case is a meal as the app
  would send it (recipes, lines with notes, method tokens, servings), plus a
  kitchen, the cooks and a serving time. It also scripts how the cook
  answers the agent's questions. The first case is the owner's real
  Christmas menu, followed by two or three smaller ones (a Sunday roast, a
  two-dish weeknight). Keyless scorers (`runner/score_feast.ts`, with
  self-tests in `run.sh`) score a plan on:
  - the checker passing
  - no tasks the night before
  - prep grouped across dishes
  - line notes turned into tasks
  - the number of questions asked
  - any hard facts a case states (Yorkshires last, the roast rests)
- **Subscription runs.** Claude Code subagents play the feast agent, using
  the real system prompts and tool descriptions. They call `feast_check`,
  and the case's script answers their questions. Each model and effort
  pairing (Opus 5.5, Sonnet 5.5) runs every case several times. A run
  records:
  - its plan and transcript (local only, `runs/`)
  - its scores
  - its turns and questions
  - the token count the subagent reports
- **Reading the tokens honestly.** A subagent's count includes Claude Code's
  own instructions and tools, so it overstates input. Output, thinking
  included, is the closer guide, and it is most of the cost. Each count is
  priced through `runner/pricing.ts`, and the overstatement is said beside
  every figure.
- **A paid check before deciding.** `runner/run_feast_live.ts` runs two or
  three cases through the `feast` function's own adapter and prompts on the
  API, answering the tools as the subscription helper does, and compares the
  billed tokens, call by call, against the subagent numbers.
- **The decision:** the model, the effort and the cap on turns per feast,
  written into this plan's *Decision log* with the figures behind them.

## Approach (slices, in build order)

1. **Domain.** The task, breakdown and plan models, the checker, and the
   nudge shift. Pure Dart, with tests. The `feast_check` command.
2. **The prompts and the eval.** The breakdown and collation prompts, the
   tool schemas, the cases and their scorers, and the subscription runs.
   This slice ends with a decision on the model, the effort and the turn
   cap.
3. **The `feast` function.**
   - A new relay beside `ask`, using the same household-key door
     (ADR-0020) and the model pin and effort that slice 2 chose.
   - It streams: Ask's 30 s, unstreamed budget cannot hold an Opus turn
     with thinking.
   - Its tools: `ask_cook`, `check_plan` and `submit_plan`.
   - The turn cap. Past it, the agent stops and shows its best plan with
     what still clashes.
   - The paid check runs here, and the model, the effort and the turn cap
     are chosen from it.
4. **Breakdown and its cache.** The cache keyed on content.
5. **The feast, the question sheet and the collation loop.** The `feast`
   table (name, day, slot, time to eat, cooks, guests, what to scale to),
   each dish a meal pointing at it; the feast's form (*New feast* and
   *Edit*) and its row on the Week; the home's kitchen (the app's form, only
   while unset, and its section in Account); the clash sheet; the saved
   plan; and *Not quite there* with *Keep planning*, which needs the relay
   to give a carried-on conversation another 31 messages each time.
6. **The timeline, read-only.** A on wide screens, C on the phone.
7. **Live.**
   - Tick a task as done: a tap, synced in the ticks table.
   - The plan's timers start themselves, and *start by* prompts fire.
   - The Now cards.
   - Nudge ± minutes.
8. **On several devices.** The plan, ticks and nudges sync, every phone
   shows the whole plan, and the timers ring on every device in the home.
   Push (below).
9. **The server plans** (see *Slice 9*). The loop moves to a
   `feast-plan` function driven step by step through Postgres (pg_net
   kicks, a pg_cron watchdog), with the app's checker compiled to JS; the
   phone asks and reads. Migration 0069; the `feast` relay kept for one
   release.
10. **The tour and a release note** (golden rule), and the simulator
    gate.

**Cut order if Christmas gets tight:** slice 8 first (one shared device), then the phone layout (tablet only), then the *start by*
prompts. Slice 9 is not in the cut order: without it a locked phone loses
paid answers. Slices 1–7 on the tablet is the smallest feast worth cooking from.

**The calendar.** A release has to reach both phones before 25 December.
Leave room for the simulator gate and the Play internal track (`/ship`)
before then.

## Progress

- **Slice 1 — built.** `features/feast/domain/`: the clock, the setup, the
  plan, `nudged`, and `checkFeast`. Each rule in *The checker* is one
  `FeastRule` with one sentence, and `app/tool/feast_check.dart` runs it as a
  command. One rule was added beyond the list above: the waits may not go
  round in a circle, since zero-minute tasks could otherwise satisfy a
  circular order. Coverage reads `required_sources` from the setup, and the
  timers' lengths from its `timers` (each timer's range by key). Which
  lines and steps count as work is decided when the setup is built (slice
  2), not by the checker. Tests in `test/features/feast/` cover each rule.
  `make analyze` is clean.
- **Slice 2 — built up to the runs.**
  - *The prompts and tools.* `supabase/functions/_shared/prompts/feast.ts`
    holds the breakdown prompt and its structured output (one recipe → tasks
    with kind, minutes, place and the oven figure the recipe gives, order, sources, hold, timer), the collation prompt, and the three
    tools: `ask_cook` (a topic, a question, 2–4 options; *Other* is always
    allowed; slice 5 took out its kitchen, cooks and serve-time topics),
    `check_plan` and `submit_plan`. The plan schema is
    what `FeastPlan.fromJson` reads: `__fixtures__/feast_example.json` is held
    to the schemas in TS and parsed and checked by the app's Dart
    (`test/features/feast/feast_schema_example_test.dart`). `ask_cook` is
    strict; the plan tools are not, since the checker parses every plan at
    the boundary. The types are `_shared/feast_types.ts`; there is no
    adapter or model pin yet (slice 3, from the decision).
  - *The cases.* `evals/datasets/feast/_SCHEMA.md` is the contract: the
    recipes as the app would send them, the setup the checker reads, the
    facts the recipes state (with a `check` where a rule can score one), and
    the cook script (answers by topic, the setup parts they settle, and
    `stand_in` for answers the owner has not given). Three local cases, built
    by `evals/runner/build_feast_case.ts` from the owner's household through
    the read-only `supabase` CLI: Christmas (five dishes; its script is the
    owner's answers from the first live run), a Sunday
    roast (Nut Roast, Roasties, Sesame-roasted Brussels, Easy Vegan Gravy)
    and a weeknight (Almond Butter Tofu Bowls, Japanese Cucumbers). An agent
    chose the two smaller menus and wrote their stand-in scripts (one fan
    oven with two shelves, four rings, one cook), for the owner to keep or
    veto.
  - *The scorer.* `evals/runner/score_feast.ts`, self-tested in `run.sh`,
    scores a run on the checker, the night before, prep grouped across
    dishes, working notes as tasks, the questions, and the facts that carry
    a check; a fact without one is reported as needing a judge.
  - *The runbook.* `evals/runner/FEAST.md` and its helper
    `evals/runner/feast_run.ts` (`deno task feast`): the brief rendered from
    the real prompts, the tool calls logged by the helper, the cook's answers
    from the script or relayed live from the owner, and the run saved in
    `evals/runs/feast/` (local only) with its scores and its reported tokens,
    priced through `runner/pricing.ts` (Opus 5.5 and Sonnet 5.5 rows) with
    the overstatement said beside them.
  - *The first runs.* Christmas once at each pairing of Opus 5.5 and Sonnet
    5.5 with low, medium and high effort; the owner answered the first (Opus,
    high) live, and the rest answered from his script. All six submitted a
    plan that passes the checker, with nothing the night before, every work
    note done as prep, and the same four questions (kitchen, cooks, serving
    time, the oven). Prep grouped across dishes is what separates them:
    Opus medium and high and Sonnet high grouped two of three chances; Opus
    low and Sonnet low and medium grouped none. Sonnet medium missed the
    stuffing's scaled ball count. One run per pairing, so variance is
    unmeasured, and the subagents' token counts are not comparable (four
    runs lost their first leg's count to a spend limit).
  - *The repeat runs.* Opus 5.5 and Sonnet 5.5 at high effort, three runs
    each on all three cases: nothing the night before in any, and every plan
    passed the checker as it then stood (see below for the re-score). On Christmas, Opus grouped prep across dishes in all three
    runs (2, 2 and 3 of 3) and Sonnet in two (2, 0, 2); Sonnet once missed
    the stuffing's scaled ball count. On the weeknight Opus asked only the
    three setup questions every time; Sonnet twice also asked about a
    one-minute overlap.
  - *What the runs exposed, now fixed.*
    - Holds come from the breakdowns. The checker trusted a plan's
      `holds_minutes`, and runs raised or cleared one to pass; now the
      setup's `holds` (see *The checker*) bounds them, and the run helper
      builds it from the run's own `breakdowns/` for `check_plan`,
      `submit_plan` and `score`.
    - The scripted cook decides. The Sunday roast's stand-in oven and timing
      answers name the temperatures (nut roast and roasties together at
      200°C, then 240°C for the sprouts with the roasties left in), and every
      script's `any` fallback is *The first option.*, not a hand-back. The
      case check refuses an answer that delegates.
    - An oven fact yields only to a temperature the cook's answers name; a
      figure the cook never named is the agent's call and is scored.
  - *The re-score.* All 22 saved runs, re-scored on these fixes at their
    recorded usage. Six plans now fail the checker, each on `holdLoosened`
    and `waitsTooLong`: Sunday roast Sonnet 1 (the roasties 35 min against
    the breakdown's 20) and Opus 2 (the nut roast's rest cleared against 30,
    then waiting 96 min); the weeknight's three Sonnet runs (the sesame, or
    the bowls, held 1–15 min against 0); and Christmas Sonnet 3 (an oven
    preheat cleared against the breakdown's 30, waiting 45). On the Sunday
    roast five of six runs lose an oven fact to temperatures the cook never
    named (the nut roast at 200°C in three, the roasties at 260°C in two,
    the sprouts at 200°C in two). Those runs were answered by the old
    script, so the Sunday roast and the weeknight want re-running on the new
    one before they count. Christmas's facts are unchanged: the owner's *All
    at 200°C* still exempts 200.
  - *The re-runs on the fixed checker and scripts.* Opus 5.5 at high, three
    runs each on the Sunday roast and the weeknight: all six pass, with
    every fact kept that could be scored. The Sunday roast now takes four
    questions (the scripted oven answer settles the clash) and groups the
    parsnip peeling across dishes in every run; the weeknight takes the
    three setup questions only. Across all fifteen Opus-high runs, one
    (an earlier Sunday roast) failed, by loosening a hold; across nine
    Sonnet-high runs, five did.
  - *Unsourced tasks.* Two Sunday plans kept the roasties in until serving
    with a passive task citing no recipe source, which carried no hold of
    its own. `taskUnsourced` now refuses a task that cites nothing.
  - *Dry prep first.* The 28 runs above predate the rule, so their checker
    results are from before it, and their breakdowns predate the `prep`
    mark, so only their line-note tasks count as prep. Checked that way, 26
    of the 28 fail it: each puts its first pot or pan on while chopping,
    crushing, grinding, peeling or beating is still to do. The two that keep
    it are the weeknight's Opus 5 and Sonnet 3, and Sonnet 3 already failed
    on a hold.
  - *Christmas under dry prep first.* Opus 5.5 at high, three more runs,
    made under an earlier reading of the rule that counted making a
    component as dry prep: all pass the checker, group all three shared
    kinds of prep, keep every fact that can be scored, and ask the same
    four questions. One was squeezed by that reading: its batter, held to
    60 minutes, had to be made before the heat and still poured within the
    hour, which pushed all its prep late. The batter is a component, so it
    no longer is held. Re-scored at their recorded usage on the corrected
    rule (line notes only, as above), all three still pass, and the earlier
    three Opus-high Christmas runs go from 5, 8 and 8 late prep tasks to 1,
    2 and 2: an egg beaten, onions and mushrooms chopped after the first
    pan goes on.
  - *Christmas under the corrected dry prep.* Opus 5.5 at high, three runs
    with breakdowns that mark prep: all pass the checker, group every shared
    kind of prep, keep every fact that can be scored, and ask the same four
    questions. Two passed on the first check; the third fixed one wait (the
    nut roast standing 23 minutes against 20) on the second. Getting ready
    ends at 11:26, 11:53 and 11:55; components are made when their dish needs
    them (the Yorkshire batter whisked at 13:10 in one run).
  - The paid check, and with it the choice of model, effort and turn cap,
    move to slice 3 (the owner's call): the `feast` function runs it on
    measured usage. The runs so far favour Opus 5.5 at high.
- **Slice 3 — built; the pin chosen; the deploy held for the owner.**
  - *The adapter.* `_shared/adapters/claude_feast.ts` pins
    `CLAUDE_FEAST_MODEL = "claude-opus-5-5"` at `CLAUDE_FEAST_EFFORT = "high"`,
    the owner's choice from the paid check, and takes a model and an effort as options. Adaptive
    thinking, no sampling parameters, no prefill, `tool_choice: auto`. It
    streams from Anthropic and folds every block back verbatim (`thinking`
    with its signature, `tool_use` with its input rebuilt from the deltas,
    text). Two calls: `breakdown`, one recipe under the structured output
    `FEAST_BREAKDOWN_SCHEMA`, checked against the schema and the dish; and
    `collate`, one turn with `FEAST_TOOLS`. A cache breakpoint on the system
    block (and the tools before it), and on a collation the automatic one on
    the growing thread. A refusal comes back empty, as Ask's does; a turn cut
    off at `max_tokens` is refused. One log line per call: model, effort,
    input, output, cache read, cache write, stop reason.
  - *The function.* `supabase/functions/feast/`, on Ask's pattern: the same
    caller gate, household key and failure codes, and no SQL
    (`no_write.test.ts`). `POST {mode: "breakdown", recipe}` or
    `{mode: "collate", messages}`. The answer is server-sent events: a
    `heartbeat` at once and every 10 s on the door's own clock (Opus thinks
    in silence, so the model's output cannot be the heartbeat), then one
    `result` (`{content, stop_reason, usage}`, or `{breakdown, stop_reason,
    usage}`) or `error`. At `FEAST_TURN_CAP` (15, provisional) agent turns it
    makes no call and answers 422 `turn_cap`. Caps: 31 messages (exactly the
    turn cap's worth), 2 MB a collation, 256 KB a recipe. Deadlines: 240 s a
    breakdown, 300 s a collation turn, inside the platform's 400 s wall
    clock; the app (slice 5) is to wait 45 s of silence and 360 s in all.
    `_shared/timeouts.test.ts` asserts the order. Registered in
    `config.toml` and deployed by name in `deploy-supabase.yml`; the README
    is the contract.
  - *The paid-check runner.* `evals/runner/run_feast_live.ts` (`--case`,
    `--model`, `--effort`, `--runs`, `--max-usd`, `--turn-cap`): pass 1 a
    breakdown per recipe, pass 2 the collation loop, with `ask_cook`,
    `check_plan` and `submit_plan` answered by the subscription helper's own
    `callTool`. It saves each run as `<model>-<effort>-live-<n>/` beside the
    subscription runs, with every call's billed usage (`calls.json`) and the
    conversation (`messages.json`), scores it with `score_feast.ts`, and
    prints the cost per pass beside the subscription runs' priced counts and
    the estimate below. It stops once the priced spend passes `--max-usd`
    ($5 by default). Its pure parts and the loop are tested over fakes; it
    has not been run against the API.
  - *Held for the owner.* The paid run itself; from it, the model, the
    effort and the turn cap; and the function's first deploy.
- **Slice 4 — built; the migration and the streams deploy held for the
  owner.**
  - *The table.* Migration `0064_feast_breakdowns.sql` adds
    `feast_breakdown`, one row per breakdown: `household_id` (the
    household, which its recipes carry, so every home shares it), `key`,
    `recipe_id` (for a reader only; a recipe's hard delete nulls it),
    `servings`, `schema_version`, `model`, `breakdown` (jsonb) and the audit
    columns. RLS through `my_family_ids()`, like the recipes; no hard
    delete. It syncs in the local `cookbook` bucket and in the cloud
    streams through the home's `cookbook_id`. pgTAP:
    `supabase/tests/feast_breakdown.sql` (shape, checks, insert-once, a
    member of another home reads and writes, another household sees
    nothing) and one more row in `rls_household_isolation.sql`.
  - *The key.* A sha-256, in hex, of the canonical JSON (keys sorted, whole
    numbers as ints) of `{model, recipe, schema_version}`, where `recipe`
    is exactly what the function is sent. The recipe's id is not in it.
    `FEAST_BREAKDOWN_SCHEMA_VERSION` (1) is new in `_shared/prompts/feast.ts`,
    held to a fingerprint of the breakdown prompt and schema by
    `feast.test.ts`, so either changing fails until the version moves. The
    app mirrors it and `CLAUDE_FEAST_MODEL` as Dart constants, and
    `feast_breakdown_key_test.dart` reads both from the TypeScript.
  - *The payload.* `feastRecipePayload` builds the recipe as the eval's
    `recipesFromRows` does, `required_sources` included, from the app's
    own `Recipe`. `evals/runner/__fixtures__/feast_recipe_turn.json` holds
    one recipe's rows and the turn the eval builds of them, and both sides
    are tested against it, byte for byte. The work words are held to the
    eval's list by a test. Where the two differ: a method in plain text is
    one text token a step (the eval has none); a recipe measure is looked
    up among the line's own target's measures; the week's line overrides
    are not applied yet (slice 5 applies them; see *Rulings so far*).
  - *The client.* `EdgeFeastRelay` posts `{mode: "breakdown", recipe}`,
    reads the heartbeats, then the `result` or `error`, and gives up after
    45 s of silence or 360 s in all (both read back from
    `feast/index.ts` by a test). Failures map as Ask's do, and each keeps
    the function's `code` (`turn_cap` included) for slice 5's loop.
  - *The service.* `FeastBreakdowns.forMeal` looks each recipe up, asks
    for the misses three at a time (a recipe on the meal twice is asked
    about once), reads and checks each answer (`feastBreakdownProblems`:
    the dish, ids, sources, ranges, `after`, and every required source
    covered), and caches only an answer that passes. A refusal, an
    unreadable answer or a failed call is never cached. A row's id is a
    UUIDv5 of the household and the key, and the connector uploads it
    insert-once, so two phones that break one recipe down at once write
    one row and the first answer up stays.
  - *Held for the owner.* The migration's cloud deploy and the cloud
    streams' deploy (both by `deploy-supabase`), with the function's.
- **Slice 5 — the app half built.**
  - *The data.* Migration 0065: `feast` (the home's; week, day, slot, name,
    `eat_at` as `HH:MM`, `eaters`, `guests`, `cooks`, `scale_to_recipe_id`), `plan_entry.feast_id` (each dish is an
    ordinary meal pointing at its feast, so shopping and Cook read it as any
    meal), `feast_plan` (one row per feast, its id a UUIDv5 of the feast, so
    two phones write one row: the plan, the setup it was checked against,
    the fingerprint, the clashes kept, the spend, and who is planning it
    now and on which phone) and `household.kitchen`. RLS through
    `my_home_ids()`; both sync configs carry the two tables. pgTAP:
    `supabase/tests/feast.sql`, two rows more in
    `rls_household_isolation.sql`; proved on an isolated stack. Migration
    0067 makes `feast.cooks` a `smallint` from 1 to 4, default 1 (a list
    becomes its length, held to 1..4); it rides with 0065, and the sync
    configs' `select *` carry it unchanged.
  - *The form and the Week.* As drawn: one row under its slot, the form's
    Guests and Cooks counts (−/+, Cooks 1 to 4 from 1), *new feast*
    at the end of every day's add line (phone and the wide day pane), the
    form's *Plan the feast*, *Plan again* or *Done*, and *Delete the
    feast* with the undo toast. Scale to stores the recipe; every dish is
    made for whole portions. *plan again* shows when the saved plan's
    fingerprint (each dish's breakdown key, so the recipe, its week line
    edits and the servings; the time; how many cook; the kitchen) no longer
    matches and no phone is planning it. *Copy last week* copies a feast
    as a feast, without its plan (`copiedFeastRowId`: an id from the source
    and the target week, so two phones write one copy), and counts it once.
  - *The kitchen.* On the home: ovens, each with shelves and sheets per
    shelf, and hob rings by size. The agent is sent each oven with
    `shelves` = shelves × sheets (its sheet places, said in the oven's
    name) and the rings' total.
  - *Planning.* `FeastPlanner` and its controller: the kitchen first when
    unset, the recipes through `FeastBreakdowns` (cache first), the first
    turn exactly as the function reads it, the loop over `ask_cook`,
    `check_plan` and `submit_plan` with the Dart checker, the conversation
    kept on the phone (a local-only table) after every step, the spend
    priced from each call's usage, and the plan saved on a pass. *Keep
    planning* sends the next round up to 10; *Start over* keeps the
    recipes and the spend; *Use it as it is* saves the best go with its
    clashes. Another phone's marker shows *Being planned on Ada's phone*
    with *Start over here*; the board has no frame for it yet.
  - *Held for the owner.* Migration 0065 and the cloud streams
    (`deploy-supabase`), with the function's deploy.
- **Slice 6 — built: the timeline, read-only** (`/feasts/:id`).
  - *The layout.* `FeastTimeline` (pure Dart, `domain/feast_timeline.dart`)
    lays a saved plan out against the setup it was checked against: a lane
    per dish with anything in the plan and none for the rest, each holding
    every task of its dish in start order; where each task sits across its
    lane (`FeastSlot`: what cooks or waits keeps the whole lane, a hands-on
    job while its dish cooks sits over the right 56% of it, two hands-on
    jobs of one dish at once take half each, and two things cooking at once
    share it the same way); jobs at the same time side by side in the
    phone's column (`feastSideBySide`, never more than the cooks); the
    kitchen's free time (no dish needing hands, from the top of the timeline
    to the serving time, two minutes or more) and the first lane with
    nothing in it for the whole of it, which says how long (`freeLane`);
    where each task is in the kitchen's words (`placeOf`: *Oven · top
    shelf*, *Oven 2 · bottom shelf*, *Hob · ring 1*, nothing for a rest; the
    shelf read from the home's kitchen while it still matches the plan's,
    two sheets to a shelf sharing its words, else *place 3*); each oven's
    temperature as spans with their changes, numbered when the kitchen has
    two; the Timers (every task on a recipe timer, and every task that
    waits alone with no station, which gets an hourglass there); the
    phone's thin bars (whatever cooks or is timed, one column per dish);
    and when the first pan goes on (a warm-up does not count; see *What
    counts as cooking*).
  - *The tablet (frame A).* From 1024 the page takes the whole window: the
    wide shell drops its rail on `/feasts/:id` (`ansiFullScreenLocation`),
    and *‹ Week* is the way back. On the left the day, the feast, its dishes,
    how many cook and time to eat (*5 dishes · 2 cooks · eat at 14:00*), a key to the dishes (each one's swatch, rail
    letter and name), and the Timers (running ones with the time left, then
    everything still to come). Time left is a span, never a clock time:
    `13 min`, `1 h 5 min`, and `0:45` only under a minute
    (`formatTimeLeft`). On the right a small *oven* over the temperature
    strips, each dish's letter and name over its lane, and the lanes, down
    the page at 64 px to ten minutes. Hands-on jobs are solid in the dish's
    colour; timers tinted with a bell and their end; anything warming with
    no timer dashed. Each says where it is under its name (a block one line
    tall says it after its name on that line); a tall hands-on job takes the
    lines its words need first, then its place, then its start. A hands-on
    job over its dish's cooking is edged in white and always at least two
    lines tall, so a short one looks longer than it lasts; where that would
    reach the next thing in its part of the lane (a block, free time's
    words) or the lane's end, it moves up to end just above it, never above
    the thing before, and with no room for two lines even then it keeps the
    room there is and its words end in `…`. The cooking block's words start
    below one at its top and stop above the next. Free time is
    hatched behind every lane, its words in the first lane with nothing in
    it, none when every lane is busy. The oven's figure is a strip from
    amber to red beside the clock, one per oven used and numbered when
    there are two (*1 · 200°C*); each change, and the first pan on, is a
    dashed line across every lane with its pill over the first lane
    (*12:25 · oven on, 200°C*, *13:25 · oven 2 on, 160°C*, *12:20 · first
    pan on*), pills that would overlap sharing a row. Temperature is said
    only there, never on a block. Then the gold serving rule, and on the day
    a green now line, with what has ended faded and a running timer filled
    up to now. It opens on now. The now line, the heat lines and the hatch
    run under the blocks, never through their words, and the now pill hides
    the ten-minute tick it would cover. Five dishes in landscape (1180) and
    four in portrait (1032, beside the 300 side column) get about 150 px a
    lane and every name reads in full, a job over its dish's cooking on its
    two lines too; five in portrait get about 120, where such a job may
    still end in `…`. A block narrower than about
    44 points inside shows its dish's letter in a badge in place of its
    words, from about a dozen dishes. No word on the timeline is ever broken
    across two lines: one wider than its block keeps to one line and ends in
    `…` (`FeastWordSafeText`).
  - *The phone (frame C).* The whole plan in one column, the same for
    everyone: jobs at the same time side by side (a lone job says its start
    beside its words; two at once leave it out for the words); the thin bars
    lettered at their heads; the first pan's dashed line; and a foot with
    the next timer to go off (the time left, as the Timers say it, and how
    many more run), or
    *Nothing cooking yet. First pan on at 11:55.* before the heat, which
    opens the Timers as a sheet, with the dish key under them. From 640 to 1023 it is this layout, centred.
  - *The plan's state.* A plan kept with its clashes lists the checker's
    sentences in amber, every one in full, and edges the tasks they name in
    amber. On the phone one clash is said in full above the lane, and two or
    more are a count whose *See them* opens them all in a sheet. The
    checker's straight quotes stay in what is stored and what the model
    reads; the app curls them only when it shows them (`curlQuotes`). A plan
    the feast has moved on from (`FeastStanding.changedElsewhere`, not on a
    day gone by) shows the Week row's amber *plan again*, which plans again.
    A feast with no plan yet, made or copied, shows *not planned* in the same
    place in grey.
  - *The palette.* The five hues, their tints and inks are
    `presentation/feast_dish_palette.dart`; dishes 6–10 are striped and
    11–15 dotted (`feastDishLook`), and a sixteenth starts the round again.
    Tests hold the order, the patterns, the light and dark split, and the
    words' contrast: 4.5 to 1 for all fifteen looks, on the solid, the tint,
    the running fill and the pattern. A patterned job's words sit on a plate
    of the solid. No test re-runs the colour-blind simulation; the hues
    themselves have not changed since the board measured them.
  - *Also ringing on* and *Ring on this phone* are slice 8's (below).
  - *Tests.* `feast_timeline_test.dart` (the layout: lanes, slots, free
    lanes, places, ovens) and `feast_timeline_view_test.dart` (both forms at
    their sizes, a lane per dish and only dishes, place words, the strip and
    pills, one oven and two, a job over its dish's cooking and how a
    stretched one moves up before the next job and the lane's end, two at
    once,
    narrow lanes, clashes kept, out of date, a sixty-task plan without
    overflow, the palette, and, in the app's real fonts, every name read in
    full at five dishes on 1180 × 820 and four on a portrait 1032 × 1376);
    `ansi_wide_shell_test.dart` holds the rail stepping aside.
  - *The simulator smoke.* `integration_test/feast_test.dart` opens the
    timeline from *See the plan*: on a phone every job in one column, the
    Timers sheet and the serving line; on a tablet a lane for each dish and
    none for an oven place or a ring, a strip for each of the two ovens, the
    second oven's pill, and the oven blocks in their dish's lanes saying
    their place (*Oven 2 · top shelf*). It opens the page again with
    `clockProvider` set to the feast's day mid-cook (the now line, a timer
    filling, its time left, what has ended faded), the page out of date
    after a week line edit, and the plan kept with its clashes. The Week row
    says *not planned* before the plan and on the copied feast. Its steps
    for the count and the dish lanes are written and not yet run on the
    simulator.
- **Slice 7 — built: live** (migration 0068 held for the owner).
  - *The tables.* `feast_tick` (a task ticked: one row per feast and task,
    its id a v5 of both, undone by `deleted_at`) and `feast_nudge` (one row
    per nudge: `minutes`, ±240 and never 0, and `kept`, the task ids that
    stayed put). Both are household-scoped with RLS and pgTAP
    (`feast_live.sql`, and the isolation file's cases), in both sync
    configs, and each row carries `plan_planned_at`: the reader keeps only
    the rows of the plan the feast has now, so a re-plan starts clean.
  - *The domain* (`domain/feast_live.dart`, pure). `FeastLive` replays the
    nudges over the saved plan in order; `feastKeptAt` is what a nudge made
    now keeps (started by now, or ticked); `feastNow` reads the Now card
    (over beats ahead beats doing beats free beats done: a hands job not
    ticked by its end holds the card, the longest over first; a tick before
    a job's end is *N minutes ahead* until that end; *free* says how long
    till the next job); `feastTimersDue` and `feastJobsStarting` drive the
    timers and the prompts. A task rings (`FeastTask.rings`) when it has a
    timer, or is a rest with no place.
  - *The page* on the feast's day: the Now card (herb green; amber when a
    job is over, *STILL GOING?* over it), the soft *After that* card under
    it on a wide screen only, and *Nudge* (−5 min, +5 min, and how far the
    plan has moved). A tap on a job ticks it, a second undoes it, through
    `ref.write`; ticked jobs are ruled through at 0.45 and leave the Timers.
    A nudged plan has the checker's rules run on it again and shows what
    clashes now, in place of the clashes kept with it. Any other day the
    page only reads, as before.
  - *On this device* (`presentation/feast_on_the_day.dart`). Wherever the
    Now card shows (the page open, and the clock on the feast's day) it arms
    `FeastOnTheDay`, starting fresh each time it is armed, a keep-alive runner that looks at
    `clockProvider` every 15 seconds and on every change: it starts each
    ringing task's timer that is running and not ticked, with what its plan
    has left of it (`CookTimers.startFeast`, id `feast:<feast>:<task>`); it
    stops the timer of a task ticked anywhere; it fires each job's *start
    by* prompt once as its start comes round (`TimerPlatform.prompt`, a
    local notification); and a feast timer the cook stops is a tick. Asks
    for notifications once, as it arms. The dock is hidden on the plan's
    page, whose side column (or sheet) lists the timers; a due one still
    raises the band, *Time’s up: <task>*.
  - *Tests.* `feast_live_test.dart` (nudges, kept, every Now card, groups,
    timers due, start-by), `feast_repository_impl_test.dart` (ticks and
    nudges on a real PowerSync schema, a re-plan's reset),
    `feast_on_the_day_test.dart` (timers start and follow, prompts once, a
    stop is a tick, a tick stops), `feast_timeline_view_test.dart` (the
    cards on both forms, ticking and undoing, *Nudge* and what it keeps, a
    nudged plan re-checked, nothing live on another day),
    `timer_chrome_test.dart` (no dock on the plan's page) and the timer
    tests for a feast's timer.
  - *The simulator smoke.* `feast_test.dart` at 13:42 checks the ovens'
    three timers started themselves and the Now card is amber; at 12:15 it
    checks the two first jobs prompted, ticks both (*15 minutes ahead*, two
    `feast_tick` rows) and nudges five minutes on (*NEXT, DUE AT 12:35*, a
    `feast_nudge` row keeping both). Its shots: `timeline-day-start`,
    `timeline-ticked-early`, `timeline-nudged`. Passes on the iPhone
    simulator; not yet run on the iPad.
- **Slice 8 — built: push** (on `feast-s8`; migration 0070, not deployed).
  - *The table.* `push_device` (0070): one row per phone or browser,
    against its person (`member_id`) in the home they live in; `platform`
    (`android`, `web`), `form` (`phone`, `tablet`, `computer`), the
    address (`token`, and a browser's `keys`), the device's IANA
    `time_zone`, `rings` (*Ring on this phone*, on by default) and
    `seen_at`. A device makes and refreshes its row through
    `push_device_register` and leaves it through `push_device_forget`
    (signing out); a client can update only `rings` on its own rows, and
    can never read a token or keys. It syncs to the home without them (both
    sync configs), so a device can say which others ring.
  - *When a timer rings.* The server works out every feast timer's end from
    the saved plan, the nudges, the extra minutes and the ticks
    (`feast_rings_between`), in
    the kitchen's own zone: the zone of the home's most recently seen
    device, else UTC (no other zone is stored anywhere). pg_cron runs
    `feast_rings_kick()` every ten seconds; when a timer has just ended (up
    to five minutes late) and no push has rung it, it posts through pg_net
    to `feast-ring`, which claims it in `feast_ring`, sends it, and marks it
    sent. A nudge, a *+1 min* or a tick moves or cancels the ring, since
    each pass reads them afresh; a re-plan starts clean. So the push is sent
    as the timer ends, at most about ten seconds late, never at its start:
    a browser cannot hold a pushed ring for later.
  - *The sender.* `supabase/functions/_shared/push.ts`:
    `sendToHousehold({householdId, kind, title, body, data, collapseKey,
    ttlSeconds})` reaches every device that rings in that home, through FCM
    HTTP v1 (a data message, high priority) to Android and Web Push
    (aes128gcm, VAPID, `push_web.ts`, checked against RFC 8291's own
    vector) to a browser. A device the push service says is gone is
    forgotten. Its header is the contract slice 9 sends through;
    `push_fake.ts` holds the fakes.
  - *What it says,* as the frame draws it. The title is the timer or its
    dish in plain words: *Nut roast is done* when the job is named for its
    dish (*Nut roast in the oven*), else the job (*Tins heating is done*),
    `doneTitle` in `feast-ring`. The line is what to do, the dish's next job
    not yet ticked (*Nut roast rests*), else the dish; the feast's name
    heads it on Android. The ring a device holds itself keeps the timers'
    own *Time’s up: <task>*. One push per timer: a later one replaces it
    (its tag is the timer's id, the same id as the local ring's).
  - *On Android* (`AnsiPushService.kt`, `PushBridge.kt`; no Flutter
    Firebase plugin). The service shows the push itself, on the timers'
    alarm channel, insistent for a minute, with *+1 min* and *Stop*. It
    shows nothing when this phone holds that timer (the feast is open here
    and rings it locally) or nobody is signed in. Firebase is in a build
    only when `android/app/google-services.json` is: the Gradle plugin is
    applied only then, the release workflow writes the file from the
    `GOOGLE_SERVICES_JSON` secret when set, and without it the phone skips
    push quietly.
  - *In a browser* (`web/push/sw.js`). Ansi's own worker, registered with
    its own folder as scope, so Flutter's loader (which replaces any worker
    on the page's scope with one that unregisters itself) never touches it.
    It shows every push, with the two buttons where the browser draws them
    (Safari draws none; a tap opens the feast). A browser subscribes only
    once its *Ring on this tablet* (or *computer*) is turned on there, as
    Safari asks for notifications only from a tap; the web build needs
    `--dart-define=VAPID_PUBLIC_KEY` (the `VAPID_PUBLIC_KEY` repository
    variable).
  - *The buttons.* *Stop* ticks the job (unless already ticked), so it stops
    on every device. *+1 min* makes the job's timer a minute longer
    everywhere: a `feast_extension` row (one per press, never edited, read
    for the current `planned_at` like a nudge) whose minutes every device
    adds to that task's length, its start unmoved (`FeastLive.extended`),
    and the server adds to its ring. On a timer already over it is a whole
    minute from now, rounded out to the plan's whole minutes. The device
    that pressed it is one of the others: a timer it holds follows the
    plan's new end (`FeastOnTheDay` retimes held timers), and the server
    pushes the new end to every device. The same goes for *+1 min* (and the
    sheet's −1 min) on a feast timer held in the app: the runner writes the
    change as an extension.
  - *The app* (`features/push`). `PushRunner` registers the device as a
    session settles, on resume (hourly at most) and on a new token; signing
    out forgets it first (`forgetPushDevice`) and the device id
    (`ansi.push.device`) is swept with the other device prefs. *Ring on
    this phone* (*this tablet*, *this computer*) is one flag on the
    device's row, shown only where push can reach: at the foot of the
    phone's Timers sheet, and on a wide screen under *Also ringing on Ada’s
    and Jun’s phones*, below the side column's timers. In a browser not yet
    subscribed it starts off, and turning it on asks for notifications
    from that tap.
  - *Tests.* pgTAP `push_device.sql` (51: the grants, registering and
    re-registering, a token moving to a new sign-in, forgetting, the rings'
    ends in a zone, nudges, extra minutes and ticks moving them, a re-plan,
    the claim and the ledger, the kick through Vault) and the isolation
    file's two cases;
    Deno `_shared/push*.test.ts` and `feast-ring/index.test.ts`; Flutter
    `test/features/push/` (the words, the repository on the real schema,
    the buttons, the two widgets); `feast_live_test.dart`,
    `feast_repository_impl_test.dart` and `feast_on_the_day_test.dart` for
    the extra minutes; the timeline's side column for the tablet's switch.
  - *Not verified here.* No real FCM or Web Push send, no Android or web
    run of the native service or the worker; the owner steps (§3e) come
    first.
- **Slice 5, the server half — built** (on `feast-slice5-ts`).
  - *The prompt.* The collation's first turn carries the setup whole
    (`serve_at`, `kitchen`, `cooks`, `dishes`, `required_sources`, the
    field names `FeastSetup.fromJson` reads), and the `<asking>` block keeps
    only the clashes and gains the wording rule (see *Pass 2*). The example
    questions are clashes, so nothing in the prompt invites a setup
    question. `ask_cook`'s topics are `oven`, `timing`, `hands` and
    `other`, and it returns `{answer}` only. The breakdown prompt and its
    schema are unchanged, so `FEAST_BREAKDOWN_SCHEMA_VERSION` stays 1.
    `__fixtures__/feast_example.json` gains `collate_turn`, the first turn
    key for key, for the app's builder to be held to.
  - *Rounds.* `POST {mode: "collate", messages, round}`, `round` from 1
    (missing or null is 1) to `FEAST_MAX_ROUNDS` (10); above it, a 400. A
    round is 15 turns and 31 messages, and the size cap scales with it, 2 MB
    a round (20 MB at round 10, inside the API's 32 MB request). At
    `round × 15` turns the door answers 422 `turn_cap` with `round`, and
    makes no call; *Keep planning* sends the same conversation with
    `round + 1`.
  - *The spend.* Every `result`'s `usage` carries `cache_read_tokens` and
    `cache_write_tokens` (the API's `cache_read_input_tokens` and
    `cache_creation_input_tokens`); the function README gives Opus 5.5's
    rates for the app to price them: $4 input, $20 output, $0.20 cache
    read, $5 cache write, per million.
  - *The evals.* The cases hold the setup whole (`setup_unknowns` is gone;
    the cook scripts' kitchen, cooks and serve-time answers moved into it)
    and their scripts answer only clashes. The scorer counts only clash
    questions, and counts a saved run's setup questions apart.
    `run_feast_live.ts` sends each turn as the door's request, held to its
    parse, and `--keep-planning N` carries a conversation into later rounds.
    A saved Christmas plan (paid run 3), replayed keyless through the loop,
    is submitted and passes the checker with one question, on the oven. The
    Christmas case's second cook is still named *Second cook*, a stand-in.
  - *Owed.* A Christmas re-run on the new prompt, to check the questions
    still cover every clash (paid, the owner's call).
- **Slice 9 — built; not deployed** (see *Slice 9*).
  - *The server.* Migration `0069_feast_runs.sql` (four tables, column
    grants, `feast_kick`, the step triggers, `feast_run_watch` every minute)
    and `feast-plan` (`step.ts`: the step machine; `store_sql.ts`: its
    Postgres seam; `live.ts`: the key door, the pool and the leases). The
    worker opens the key through `openFamilyDoor`, the door every Claude
    function opens. Notices go through `_shared/feast_run_notify.ts`
    to slice 8's sender: *Claude has a question*, the one reminder (which
    replaces it), *Planned*, *Not quite there*, and a stop with a reason; a
    cook's own *Stop planning* pushes nothing.
  - *The bundle.* `feast_domain.js` (130 KB at `-O2`) and a committed
    parity corpus of 49 inputs from the repo's fixtures and their mutants,
    answered by the VM (`app/tool/feast_parity.dart`); `make feast-bundle`
    rebuilds both and runs the bundle over the corpus in Deno, and `app.yml`
    fails on a stale copy.
  - *The app.* `FeastRunRepository` asks (a run and its dishes) and replies;
    the controller maps the newest run to the screen. The relay, the
    phone's loop, its conversation table and the pricing are gone; the
    `feast` function stays deployed, unchanged, for the old builds.
  - *Proved.* Deno: the step machine over fakes and the handler. pgTAP:
    `feast_run.sql`, and two rows in `rls_household_isolation.sql`; the
    notices' words in `_shared/feast_run_notify.test.ts`. An end
    to end run on an isolated stack: kicks queued by the triggers, the
    recipes, a question answered by a reply, a check, a submit, the plan
    written to `feast_plan`, and a second run taking the recipe as *done
    last time*. The simulator smoke plays the server in the app
    (`integration_test/support/feast_server.dart`).
  - *Owed.* Deploy: the function secret `FEAST_PLAN_SECRET` and the Vault
    values `feast_plan_url` and `feast_plan_secret` on each stack, before
    the release. The `feast` relay's
    deletion, the release after.

## Acceptance criteria

- [ ] *New feast* on a Week day goes straight into planning; the feast is
      one meal-sized row with a meal row's controls; *Edit*'s button is
      *Plan again* after a change the plan depends on, else *Done*; the
      row's *plan again* only after a change made elsewhere; ordinary meals
      of several recipes stay ordinary.
- [ ] The home's kitchen is asked once, by the app's form, and edited in
      Account. The agent asks only about real clashes, each as one question
      with options and *Other*, in a person's kitchen words.
- [ ] Every saved plan passes the checker.
- [x] The checker has tests for each rule.
- [ ] A recipe edited after its breakdown was cached gets a fresh
      breakdown. One that was not edited makes no model call.
- [ ] Dry prep comes first, before any heat, grouped by task across
      dishes, and is drawn from the line notes. Components are made when
      their dishes want them.
- [ ] Nothing in the plan comes before the day it is cooked.
- [ ] Timeline A on wide screens and C on the phone: the timers' ends, the
      *start by* points and the free time all visible. (Built in slices 6
      and 7; a *start by* is a prompt as the job comes round, not a mark
      on the timeline.)
- [x] Tick, the plan's own timers, and Nudge (shift only, offline).
- [ ] The whole plan on the tablet and every phone; the timers ring on
      every device of everyone in the home. No plan has more hands-on jobs
      at once than the feast's cooks.
- [ ] A Feast eval dimension (`evals/`) over cases that include this
      Christmas dinner. Subscription runs and a paid check are recorded,
      and the model, the effort and the turn cap are chosen from them.
- [ ] Board `feast.html`. This plan, the roadmap, `ARCHITECTURE.md` and the
      feature README are updated. A tour and a release note.

## Push (slice 8)

Timers are device-only (`features/timers`). A feast's timers also reach
every device of the home by push, so they ring with Ansi closed:

- **When.** The server sends a timer's push as it ends, read from the plan,
  the nudges and the ticks every ten seconds (pg_cron, `feast-ring`). A
  timer starting, or a tick or a nudge, is what sets or moves that end.
- **Where.** Firebase Cloud Messaging to the Android phones, and standard
  Web Push (VAPID keys, no account) to the iPad's installed web app.
- **Device tokens per member.** Each phone or browser registers its address
  against its person, in `push_device`; *Ring on this phone* is a flag on
  that row.
- **The keys.** The owner makes one free Firebase project and sets its
  service-account key, and a VAPID key pair, as function secrets
  (`docs/cloud-setup.md` §3e). There is no third service.
- A notification carries *+1 min* and *Stop*, and each changes the timer
  everywhere: *Stop* is a tick, *+1 min* an extra minute on that job.
- **The sender** (`supabase/functions/_shared/push.ts`) is one call any
  server door can make; slice 9's pushes go through it.

## Slice 9 — the server plans

How a device starts, reads and answers a run is now
[plan 0072](./0072-feast-planning-online.md): online calls to the server
(`feast_planning`, `feast_plan_start`, `feast_plan_reply`) instead of the
device's synced copy, and no device inserts a run, its dishes or a reply.
This section stays true of the server's loop; where it says the app inserts
or syncs a row, plan 0072 holds.

Today the whole planning loop runs on the phone: `FeastBreakdowns` fans out
the breakdowns, `FeastPlanner` and `FeastCollation` run the rounds, the Dart
checker answers `check_plan` and `submit_plan`, and the conversation is kept
in the local-only `feast_conversation` table. The `feast` function only
relays each model call over SSE. A plan takes minutes, and when the phone
locks or Ansi goes to the background both SSE streams close: the function
logs `connection closed before message completed`, and an answer already
paid for is lost. Slice 9 moves the loop to the server. The phone asks for a
plan and then only reads how it is going, so it can be locked, put away or
switched off.

```
app ──Plan the feast: feast_run + feast_run_dish rows (PowerSync upload)──▶ Postgres
                                                                              │ trigger
          pg_net ◀────────────────────────────────────────────────────────────┘
            │  {run_id}
            ▼
   feast-plan (edge function): claim a lease → ONE step → commit its result
            │   a recipe's breakdown (cache first), or the first turn, or one
            │   collation turn with its tools run (the checker, compiled from
            │   the app's Dart), or an answer, Keep planning or Use it as it is
            ▼
   Postgres: the step's answer and its spend, in one transaction ──trigger──▶ pg_net ──▶ next step
   pg_cron, every minute: a runnable run with no live lease is kicked again
every device ◀──PowerSync── feast_run, feast_run_dish: progress, the question, the outcome
```

### The shape

- **The app asks; the server plans.** *Plan the feast* (and *Plan again*,
  the row's *plan again*, *Start over*) inserts one `feast_run` and one
  `feast_run_dish` per dish. The app still builds what is planned from, with
  the Dart it has now: each dish's payload (`feastRecipePayload`, the week's
  line edits applied), the home's kitchen, the time to eat, the cooks, the
  servings and the fingerprint. The recipes and the week's edits are on the
  phone already, and the server would otherwise need a second reader of
  recipe rows. The household's own key pays, as it does today, so a request
  the app shapes is no new trust; the server still caps sizes and checks the
  run's home against the feast's.
- **One step is one edge invocation, and at most one model call.** The new
  function `feast-plan` takes `{run_id}`, claims a lease, answers `202` at
  once, and does the step inside `EdgeRuntime.waitUntil`, so the platform's
  150 s idle timeout never applies (it bounds the response, which is sent).
  What binds is the worker's 400 s wall clock and its 2 s of CPU. A step is
  one of:
  - **a recipe**: the cache looked up by key, a breakdown on a miss (its 240 s
    deadline), the answer checked, cached and its spend added. Three recipes
    are leased at once, as on the phone today, each its own model call in the
    same worker or in another kick; each dish finished kicks the run again,
    which leases the next one waiting;
  - **the start** (no model call): the setup and the first turn, from the
    breakdowns, by the compiled Dart (`feastSetupFor`, `feastCollateTurn`);
  - **a turn**: one collation call (its 300 s deadline), then its tools run
    in the same step: `check_plan` and `submit_plan` by the compiled checker
    (well under a millisecond, see *The checker on the server*), `ask_cook`
    by pausing the run with its question;
  - **a reply**: an answer, *Keep planning*, *Use it as it is* or *Stop*,
    applied (no model call), and the next turn kicked.
- **Steps chain through the database.** Each step commits its result, and an
  `after` trigger on the row it changed calls `feast_kick(run_id)`, which is
  `net.http_post` to `feast-plan` (the triggers: a run asked, its step
  moved while it can run, a dish asked or settled, a reply). pg_net sends a
  request only once its
  transaction commits, so a step is kicked exactly when the state that wants
  it is saved, and never for a step that rolled back. A device's reply kicks
  the same way, from the trigger on `feast_run_reply`. The URL and the
  worker's secret live in Vault (`feast_plan_url`, `feast_plan_secret`), set
  once per stack; the request's 2 s pg_net timeout is all the `202` needs.
  `feast-plan` is deployed with `verify_jwt = false` and refuses any call
  without that secret. A local stack needs `[edge_runtime] policy =
  "per_worker"` in `config.toml`, or the CLI ends each worker with its
  request and the step with it.
- **A watchdog restarts a stuck step.** `pg_cron` runs `feast_run_watch()`
  every minute: a run (or a dish) in a runnable state whose lease has lapsed,
  or that was kicked over a minute ago and never claimed, is kicked again. A
  lease is 420 s, longer than any worker can live, so a live step is never
  doubled. A worker's 400 s covers everything it serves, so a step that
  lands on a worker already busy for a while can be cut short; the
  worker's `beforeunload` (the platform's shutdown event) ends its leases
  early, so such a step is retried within the minute. A step tried three
  times without moving stops the run with *Couldn't reach Claude*; *Try
  again* resets the count. The watchdog also stops a run waiting on a
  question once the feast's day has passed everywhere (midnight UTC two
  days after its date), and clears the old builds' marker with it.
- **Retried steps never pay twice for an answer that was stored.** Every
  paid answer is written before anything acts on it, in the same transaction
  as its spend: a breakdown into `feast_breakdown` (its id the v5 of the
  household and key the app already uses, insert-once), a turn into
  `feast_run_message` at its sequence number (primary key `run_id, seq`). A
  step first looks for its answer, and only calls the model when it is not
  there. The one way left to pay twice is a worker killed between the
  model's last byte and that commit; it costs that one call, once, and the
  spend cap bounds it.
- **Each step re-reads the run** before paying: a run that was stopped,
  replaced by a newer run of the same feast, or whose feast was deleted or
  is past, ends without a call.

Weighed and not chosen: **self-invocation** (each step `fetch`es the next
inside `waitUntil`) loses the chain whenever the worker dies between its
commit and the fetch, needs the function to know its own URL, and still
needs a watchdog; **pg_cron alone** as the driver adds up to a minute
between every step, and a plan has ten to twenty; **one long invocation**
cannot hold two waves of breakdowns or several turns inside 400 s.

### The tables (migration `0069_feast_runs.sql`)

Household-scoped (the home, `my_home_ids()`), soft-deleted, no unique index
beyond the id (0011's doctrine), pgTAP in `supabase/tests/feast_run.sql` and
rows in `rls_household_isolation.sql`; proved on an isolated stack.

- **`feast_run`**, one per go at planning a feast, synced. The app inserts
  `id`, `household_id`, `feast_id`, `fingerprint`, `inputs` (the payloads,
  kitchen, time, cooks, servings, title and day), `requested_by` and
  `requested_device`; the column grants allow nothing else, and nothing to
  update. The server writes the rest: `status` (`queued`, `recipes`,
  `planning`, `asking`, `ready`, `not_quite`, `kept`, `capped`, `stopped`,
  `replaced`), `round`, `turns`, `spent_usd`, `carried_usd` (what earlier
  runs of this feast cost since its last plan was kept, whatever they were
  planned from: *Start over* keeps the spend),
  `cap_usd`, `setup`, `question` (`{tool_use_id, topic, question,
  options}`), `answers` (`[{topic, answer, member_id}]`), `best_plan`,
  `best_violations`, `error` (`{message, code}`), `started_at`,
  `planning_started_at`, `finished_at`, `asked_at`, and the server-only
  `lease_until`, `lease_id`, `attempts`, `step` (a counter each committed
  step moves, which the trigger watches), `kicked_at` and `reminded_at`
  (the one reminder, slice 8's to send). The streams select it with an
  explicit column list that leaves out `inputs`, `setup`, `best_plan` and
  the server's bookkeeping, as `household_member` does.
- **`feast_run_dish`**, one per dish of a run, synced: the app inserts `id`
  (a v5 of the run and the dish's place), `run_id`, `idx`, `dish`, `title`,
  `recipe_id` and `payload`; the server writes `breakdown_key` (computed
  again by the compiled Dart, never taken from the app), `status`
  (`waiting`, `going`, `done`, `done_before`, `failed`), `took_ms`,
  `spent_usd`, `error`, and its lease. The planning screen's recipe rows
  read it. `payload` stays out of the streams.
- **`feast_run_message`**, the conversation, server-only: `run_id`, `seq`,
  `role`, `content` (jsonb, verbatim, thinking signatures included),
  `usage`, `created_at`, primary key `(run_id, seq)`. RLS on, no grant to
  any client role, never synced (it is megabytes, and no device reads it).
  It replaces the phone's `feast_conversation`.
- **`feast_run_reply`**, what a cook says to a run: `id`, `household_id`,
  `run_id`, `kind` (`answer`, `keep_planning`, `use_as_is`, `stop`,
  `allow_more`, `try_again`), `tool_use_id`, `round`, `answer`,
  `member_id`, `device`, `created_at`, and the server's `applied_at`. An
  answer carries its `tool_use_id` and its words, and nothing else does.
  Insert-only on the device (PowerSync `insertOnly`, never synced down),
  uploaded as a plain insert (the connector's `insertOnlyTables`: a client
  has no `select`, so it cannot `on conflict`, and a repeat's `23505` is
  taken as sent). The server applies replies in order, each once: the
  first that fits the run as it stands wins, and the rest are marked
  applied and do nothing. An insert-only RLS policy (`my_home_ids()`).
- **`feast_plan`** is unchanged. The server writes it (its id the v5 of the
  feast, as now), sets `planned_by` to whoever asked, and sets the
  under-way marker (`planning_member_id`, `planning_device`) while a run is
  going, for the old builds' sake (see *Old builds*).
- `pg_net` and `pg_cron` are created in the migration (`create extension if
  not exists`); `feast_kick` and `feast_run_watch` are `security definer`
  with a pinned `search_path`, granted to no client role.

### The checker on the server

ONE checker: the app's Dart, compiled to JS with `dart compile js`, as the
share page already is (`scripts/share_bundle.sh`).

- **Pure.** `feast_check.dart` imports only `dart:convert`, `package:meta`
  and three files of its own folder (`feast_clock`, `feast_plan`,
  `feast_setup`, which bring `feast_json`). The wider bundle the server needs (the key,
  the breakdown's checks, the setup and the first turn) adds `package:crypto`,
  `freezed_annotation`, `core/units` and `recipes/domain`: no Flutter, no
  Riverpod. dart2js refuses `dart:ui`, so compiling is the purity check.
- **Size.** The checker alone is 99 KB of JS (32 KB gzipped) at `-O4`; the
  whole bundle 125 KB at `-O4` and 131 KB at `-O2` (40–42 KB gzipped).
  Loading it in Deno takes about 3 ms.
- **Same answers.** The spike ran the bundle in Deno 2.9.5 and the Dart VM on
  3,267 checks, every saved plan of the local eval runs (121, each against
  its case's setup and its own breakdowns' holds) and 26 mutants of each
  (shifted starts, stretched and zero tasks, dropped tasks, duplicate ids,
  unknown waits, circles, unknown dishes and ovens, no sources, loosened
  holds, every task hands-on, one oven temperature each, one ring, one cook,
  an early serving time, and unreadable clocks, minutes, kinds, labels and
  kitchens). All 3,267 answers were byte-identical, at `-O2` and `-O4`,
  every rule but `beforeTheDay` firing (a plan read from JSON cannot start
  before the day; only a nudge can). The breakdown key (11 recipes), the
  breakdown's checks (298) and the setup and first turn (37 runs) matched
  byte for byte too.
- **CPU.** A check of the largest real plan (41 tasks) takes 0.3 ms warm and
  about 10 ms on its first call; a 205-task plan (that plan five times over)
  21 ms cold and 5 ms warm. The edge runtime allows 2 s of CPU a worker.
- **How it ships.** The entry is `app/lib/features/feast/server/
  feast_server_main.dart` (`dart:js_interop`, beside the share page's), and
  exports four functions on `globalThis`: `ansiFeastCheck`,
  `ansiFeastBreakdownProblems`, `ansiFeastBreakdownKey` and
  `ansiFeastBegin`, each JSON in and JSON out. `scripts/feast_bundle.sh`
  (`make feast-bundle`) compiles it at `-O2` (the small size cost buys the
  VM's type checks) to `supabase/functions/feast-plan/feast_domain.js`,
  committed and excluded from `deno fmt` and `lint`, then runs a smoke in
  Deno over the committed fixtures (`feast_example.json`,
  `feast_recipe_turn.json`) against answers the VM wrote. **CI keeps it
  fresh** as it does the share page: `app.yml` rebuilds the bundle with the
  pinned Flutter's Dart and fails on `git diff --exit-code`, so a checker
  change that is not recompiled cannot land. The parity corpus itself is the
  owner's household, so it stays local; a synthetic corpus of the fixture's
  mutants, with the VM's answers, is committed beside the smoke.

### `ask_cook` across devices

- The run pauses at `asking` with its `question` on the row, and every
  device of the home shows the clash sheet: PowerSync brings it, and slice
  8's push says *Claude has a question about Christmas dinner* to every
  device that rings.
- **The first answer wins.** Each device writes its answer as a
  `feast_run_reply`. The step that applies them takes the first whose
  `tool_use_id` is the one waiting, skips the rest, adds the `tool_result` and the answer (with who gave it) to
  `answers`, and kicks the next turn. A device that answered second sees the
  question go and the winning answer in the list (*Ada chose*); a phone
  whose sheet was open has it closed, and reads *Claude has Ada's answer
  and is carrying on.*
- **Nobody answers.** A waiting run costs nothing, and holds its place:
  any device opening the feast shows the question. When the feast's day has
  passed, the watchdog stops it (a past feast has no planning). A run picked
  up after more than five minutes pays again to rewrite the prompt cache
  (about $0.10–0.40 for a Christmas conversation), and the spend shows it.
  How long it waits, and whether anyone is reminded, is Simon's (*Open
  questions*).

### The key and the spend cap

- **The key.** The worker never sees a caller's token. It reads the run's
  home, takes the household as `household.cookbook_id`, and opens its key
  with `openFamilyKey` and the same key doors and KEKs as every Claude door,
  wrapping the adapter with the same watch, so a refusal or an empty balance
  marks the household's key state as it does today. A key failure stops the
  run with the shared words (`no_key`, `key_refused`, `no_credit`,
  `key_unreadable`); `busy` is retried after a minute by the watchdog, and
  and stops the run after three tries. A refusal, or a turn that calls no
  tool, stops the run with its own sentence (*Claude wouldn't plan this
  one.*, *Claude stopped before the plan was done.*).
- **The cap.** `cap_usd` is set by the server ($5.00), never by the app.
  Before every paid call the worker checks `carried_usd + spent_usd`
  against it and refuses to start a call at or past it, so a run can pass
  the cap by at most one call (the largest measured was about $0.26). The
  run then stops at `capped`, with its best go if it made one. The spend is
  priced on the server, at the rates the README gives, from each call's
  billed usage, and the app only reads it.
- **The cache.** Breakdowns are read from and written to `feast_breakdown`
  by the worker, as the service role, with the key the compiled Dart
  computes. A recipe broken down on any device or by any run is never paid
  for again, and two runs that miss one recipe at once write one row.

### What leaves the phone

- **Deleted:** `FeastBreakdowns` (`feast_breakdowns.dart`), the loop and the
  conversation in `feast_collation.dart` (the question's parsing moves to the
  worker), `feast_relay.dart`, `remote_feast_relay.dart`,
  `feast_conversation_store_impl.dart`, the local-only `feast_conversation`
  table, and the pricing in `feast_spend.dart` (its `formatFeastSpend`
  stays). Their tests go with them. The under-way marker's writers go too:
  a new build neither writes nor reads it.
- **Stays:** the payload, the inputs and the fingerprint
  (`feast_recipe_payload.dart`, `feast_inputs.dart`, `feast_breakdown_key.dart`),
  the checker (the timeline re-checks a nudged plan with it), and the
  breakdown's model and checks, now compiled for the server as well.
- **Thin:** `FeastRunRepository` (`feast_run.dart`) has `start` (one run,
  its dishes) and `reply` (one insert, of any kind), and watches the feast's
  newest run with its dishes (one query selecting a column of every table
  it reads, the feast's plan row included). `FeastPlanner` only reads what
  the feast is planned from and builds the request. The controller maps the
  run to the screen: *Going through the recipes* from the dish rows,
  *Working out the timings* while it plans, the clash sheet while it asks,
  then *Ready* (from the feast's plan row), *Not quite there* (the cap its
  variant), *Planning stopped* for a cook's stop, or the failure screen,
  which shows the server's sentence and keeps the code for *Copy details*.
  A failure on the phone itself says *Something went wrong on this phone.
  Try again.*
- **What the screen says.** *Fine to leave* becomes *Fine to lock the phone.
  Claude carries on, and every phone here shows it.* The clocks count from
  the run's own times, so every device shows the same. *That took too long*
  (the app's six-minute wait) goes: nothing on the phone waits on Claude any
  more; a run the watchdog gives up on says *Couldn't reach Claude*.
  *Being planned on Ada's phone* and *Start over here* go: it is the home's
  run, the same on every device, and it says who started it. A new ending,
  the cap, is drawn (see *Board*).

### Old builds

v0.45.0 phones run the loop on the phone, through the `feast` relay. The new
build neither calls the relay nor reads `feast_conversation` or the
under-way marker, and the old one never reads `feast_run`. The plan the server writes is the `feast_plan`
row the old build already reads, so there is no reader to ship ahead of a
writer, and one order: deploy-supabase (migration 0069, the streams,
`feast-plan`, the Vault values) first, then the release.

- **The relay keeps working for one release.** `feast` stays deployed,
  unchanged, until both phones are on the new build; its deletion (the
  function, its deploy line, `FEAST_APP_*` and their rows in
  `timeouts.test.ts`) is the release after.
- **They meet on `feast_plan`.** A server run sets the under-way marker with
  the requesting device, so an old phone opening that feast shows *Being
  planned on Ada's phone* and stays out unless told *Start over here*. If it
  does, the last plan saved wins, as two old phones do today. The release
  note says to update both phones before planning.

### How it meets slice 8

Slice 8's sender and its device-token table carry two more kinds of push,
nothing else changing: *Claude has a question* when a run reaches `asking`,
and *Christmas dinner is planned* (or *not quite there*, *stopped*) when it
ends. Both go to every device of everyone in the home with *Ring on this
phone* on, and open the planning screen. The worker calls the sender after
its commit, as a timer start does. Slice 9 works without slice 8: the
progress, the question and the outcome sync to any device that opens Ansi.

### Board

`feast.html` has four frames for it: the timings with the phone locked
away, a clash answered on another phone and the cap reached are built;
the two planning pushes on the lock screen are slice 8's.

### Tests

- Deno: `feast-plan`'s step machine over fakes (a fake model, a fake
  database seam, a fake clock): each step's idempotency (a stored answer is
  never paid for again; a retried turn reads its stored reply), leases, the
  cap, a reply applied once, a stale `tool_use_id` refused, a stopped or
  replaced run paying nothing, and the turn cap per round. `timeouts.test.ts`
  gains the worker's rows: each step's deadline plus overhead under the
  wall clock, the lease over it, the pg_net timeout under the `202`.
- The bundle's smoke (`make feast-bundle`) and its freshness in `app.yml`.
- pgTAP: the four tables' grants and RLS (a client cannot write a status, a
  lease or a message, or read `feast_run_message`), insert-once replies,
  `feast_kick` queuing one `net.http_request_queue` row per committed step,
  and `feast_run_watch` kicking exactly the lapsed runs.
- Dart: `FeastRuns` on a real PowerSync schema, the controller's states from
  run rows, and the connector's jsonb and insert-once lists.
- Simulator: `feast_test.dart` drives the screens with the server played in
  the app (`support/feast_server.dart`, at `feastRunRepositoryProvider`): it
  moves each run as the flow says, writes the plan to the feast's row as
  sync would, and applies the cook's replies. `feast-plan` itself can run a
  scripted model on a local stack (`FEAST_PLAN_SCRIPT`, the import door's
  replay switch), which the smoke does not use.

## Steps first (2026-12-25)

The owner cooked Christmas dinner from the plan on the wide screen and found
it "pretty unusable": too many ellipses to read the steps, and the
ingredient amounts too hard to see to get the right things out. A lane per
dish gives a two-minute job eleven pixels, so its words were always going to
be cut; the drawing shows how the day fits together, not what to do.

Ruling: the plan opens on **Steps**, every task in start order with its
instruction in full and its amounts on it; **Ingredients** is one list of
what to get out, each dish's amount apart; the lanes stay unchanged as
**Timeline**, the overview. The phone has the same three. The Now and After
that cards say their jobs in full on a wide screen. Nothing changes in the
plan, the server or the database: the amounts are read from the recipes on
the device through each task's `sources`, and a dish whose steps have
changed since the plan was made shows none on its steps rather than guessed
ones. The owner then found the first Ingredients page out of style
with the app, so it reads as Shop does. Behaviour: `features/feast/README.md`; frames: `feast.html`.

## What the first feast found (2026-12-25)

The owner cooked the whole of Christmas dinner from the plan, nearly all of it
from Steps and Ingredients. What turned up, and where each stands:

- **Warnings after *Nudge* — fixed.** The plan had been moved 35 minutes
  earlier, and at 14:06 it listed 28 clashes: the checker's full rules, run
  over jobs long finished and against the original serving time. Now only
  clashes between jobs still to do are said (`feastClashesLeft`).
- **The recipe from the plan — built.** A job's dish name opens its recipe at
  that step.
- **What a tick means on something cooking — built.** A timer started itself
  at its planned time and a tick said the thing was done, so a tick as it went
  in the oven stopped its timer before it ran. The owner would rather tap as it
  goes in, and have that start the timer. First drawn as one row with *Start*
  and *Done*; the owner asked for two, put in and take out, so the countdown
  sits where the cook will be and nobody scrolls back. Nothing starts by itself
  now. Ruled by the owner: something that goes in late moves dinner, by only
  what the plan's slack does not take up. A synced row per start
  (`feast_start`), and the server's rings count from it.
- **Editing the plan, ahead and on the day — built.** Above all reordering the
  steps to suit the moment. The cook picks the order and the device works out
  the times; a clash is said under the step that was moved, with the nearest
  time that works. Ruled by the owner: it takes the place of *Nudge*. Kept as
  `feast_edit` rows, so *Plan again* asks before it replaces them.
- **Older builds in a home.** A phone on v0.50.0 still starts the plan's timers
  itself and does not write starts, so what it holds rings only there. The home
  should update together.
- **One ingredient in two units — open, minor.** Breadcrumbs read 4 oz for one
  dish and 270 g for another, as their recipes do.

## Open questions

- **Where the plan lives — answered.** In a table of its own, `feast_plan`,
  household-synced and linked to the feast, one plan per feast (see *Rulings
  so far*). It follows the breakdown cache's pattern: a migration, a line in
  each sync config, and pgTAP. Ticks and nudges from two phones never merge
  into it: they have small tables of their own, `feast_tick` and
  `feast_nudge`.
- **The board's open choices — answered.** The owner answered the whole
  *Open on the board* list in his second review; each answer is a ruling
  above.

- **Slice 9's questions — answered.** The owner ruled all six:
  1. *A question waits* until the feast's day has passed, with one push
     reminder an hour after it was asked (slice 8's sender).
  2. *The $5 counts* everything this feast's plan has cost, recipes and
     *Start over* included, until it is planned: the screen's *Spent so
     far*.
  3. *At the cap* the run stops; *Not quite there* offers *Allow another
     $5* (raises this feast's cap and carries on), *Use it as it is* (when
     there is a best go) and *Start over*.
  4. *Stop planning* is on the wait screen and the question sheet; what was
     spent stays spent.
  5. *The Week row* says *planning* in grey while the server plans, and *a
     question* in amber while Claude waits on one.
  6. *Slices 8 and 9 ship in one release*, built side by side.

## Decision log

- 2026-12-13 — Direction agreed in conversation (see *Rulings so far*). An
  earlier proposal had a deterministic backward scheduler place the tasks;
  the owner preferred agent synthesis, and the code kept the checker's role.
- 2026-12-13 — First cost estimate, before any measurement: about $2–4 for a
  six-dish feast planned from scratch on Opus 5.5 ($4 / $20 per million
  tokens, $0.20 for cache reads), mostly output and thinking. A plan made
  again from cached breakdowns costs about $1–2. These figures are what
  slice 2 measures, and they set no decision.
- 2026-12-14 — Second estimate, from the sizes Christmas run 8 actually
  sent and produced (five breakdowns, four questions, one check, one
  submit; Opus 5.5 at high): about $1.10–2.40 from scratch and $0.75–1.60
  from cached breakdowns, at 3.5 characters a token. Input is about $0.10
  of it; visible output (the breakdowns and the plan, sent twice) about
  $0.25; the rest is thinking, which the subscription runs cannot see and
  which sets the range. A second check adds about $0.30. The paid check
  replaces this with measured usage.
- 2026-12-14 — The paid check: three Christmas plans on Opus 5.5 at high
  through the real adapter cost $0.84, $1.00 and $1.02, billed. The five
  breakdowns are $0.25 of that, and they are cached; a plan from cached
  breakdowns is about $0.60–0.77. Each asked four questions and took six or
  seven turns; the largest single output was 13k tokens. All passed the
  checker; run 1's two missed facts were a scorer fault (fixed) and three
  uncited breakdown tasks (now refused). The owner chose **Opus 5.5 at high
  effort, 15 turns**.

- 2026-12-16 — Slice 9's engineering choices (the product ones are *Open
  questions*). **Chaining:** each step commits, and a trigger kicks the next
  through pg_net (sent only on commit), with a pg_cron watchdog every
  minute and 420 s leases; the step runs in `EdgeRuntime.waitUntil` behind
  a `202`. Self-invocation was refused (a kick lost between commit and
  fetch), pg_cron alone (a minute between steps), one long invocation (400 s
  holds neither two waves of breakdowns nor several turns). **Idempotency:**
  every paid answer is stored with its spend in one transaction before it
  is acted on, and a step looks for its answer before it calls. **The app
  builds the inputs** (payloads, fingerprint) with the Dart it has; the
  server recomputes each breakdown key. **One checker:** the app's Dart
  compiled to JS at `-O2`, committed beside `feast-plan`, kept fresh by CI
  as the share page is; the spike found it identical to the VM on 3,267
  checks. **The conversation** lives server-only in `feast_run_message`;
  replies are plain inserts, applied in order, and the first that fits the
  run is the one kept. **The cap** is checked before each paid call, so a run passes it by
  at most one call. **The relay** stays one release for v0.45.0 phones.
- 2026-12-16 — Slice 8's choices. **+1 min is everywhere** (the owner's
  ruling) and is kept as its own synced table, `feast_extension`: one row
  per press holding the minutes added to one task, summed by every device
  (`FeastLive.extended`, applied after the nudges) and by
  `feast_rings_between`. Not a one-task nudge: a nudge moves a task's
  start, would tell the Now card the plan *moved* a minute, and the
  previous release would replay it as a slide of the whole plan. Rows, not
  one edited total, so two phones pressing at once both count; a press on
  an overdue timer writes enough minutes for a whole minute from now. A
  held timer follows the plan's end, so the pressing device behaves like
  the others. **The push is sent at each timer's end,** found every ten
  seconds by pg_cron, never scheduled ahead: a browser cannot hold a push
  for later, and a nudge, extra minute or tick in the meantime is read
  afresh. **The kitchen's time zone** is that of the home's most recently
  seen device (else UTC), as no zone is stored elsewhere. **Ring on this
  tablet** sits under *Also ringing on* in the wide side column (the
  owner's ruling); on Android it is the same flag as the phone sheet's. **The
  words** are the frame's (the owner's ruling): the timer or dish *is
  done*, then the dish's next job. Smaller ones: the switch's noun follows
  the device (*phone*, *tablet*, *computer*); a browser's switch is off
  until tapped, since Safari asks only from a tap; Safari draws no buttons,
  so there a tap opens the feast; the iOS app has no push (no Apple
  program, so the iPad is the installed web app); the feast's name is the
  Android notification's subtext.

## Step-done checklist

- [ ] Roadmap row updated: status flipped, one line on what shipped and what
      was deliberately deferred.
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area
      touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [ ] `make test-sim` (or the `sim` dispatch from a cloud session) run, and
      the result recorded here.
- [ ] Tech-debt rows added for corners knowingly cut.
- [ ] Any migration's cloud push recorded in the roadmap row and the
      `docs/cloud-setup.md` ledger.
- [ ] `make ci` green.
