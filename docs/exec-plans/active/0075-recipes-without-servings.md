# Exec plan: Recipes without servings, and making a batch ahead

- **Status:** built, every phase; stays active until it has been used on the phones
- **Owner:** Simon (rulings), agents in lanes
- **Roadmap step:** — (owner's ask: a spice mix or a mincemeat is an ingredient, not a meal)
- **Created:** 2026-12-25

## Goal

A garam masala can be saved without saying how many it serves, and nothing
in the app then makes a serving up. It can be made as a batch on a day with
nobody eating it, and later recipes use that jar until it is said to be gone,
with nothing to cook or buy for it. What is left in it is counted, as a
leftover is.

## What is wrong today

- `recipe.servings_base` is `not null default 1`, so a spice mix says
  *serves 1* and prints a whole jar's macros and cost as one serving: an
  invented number (invariant 3).
- Import already reads *MAKES 1 CUP* as no servings
  (`supabase/functions/_shared/prompts/extraction.ts`), and
  `HeaderDraft` then fills in 1.
- **Serves cannot be cleared.** The first MAKES amount clears only by
  deleting its text, and takes the second with it (`withYield`). Only the
  second has an ✕.
- A curry wanting 2 tsp of garam masala cooks about 0.06 of a batch and
  shops for a gram of cumin, every week. A jar already made is not known.
- Only the Shop's search field had a clear button.

## Rulings

Taken with the owner on 2026-12-25, against the canvas
[Recipes without servings](https://claude.ai/artifact/2BSa3LgTAzpNyDLnQ93312),
which is the source for the board frames.

1. **Serves is optional** (option A). No *meal / ingredient* switch: a ragù or
   a pesto is both, and says so by filling in both Serves and Makes. Servings
   do not become a kind of Makes either.
2. **One rule for an optional value: + adds it, ✕ clears it.** Empty is a
   dashed button (`+ servings`, `+ grams, cups, pieces`), set is the control
   with an ✕ at its right. `−` still stops at 1. Each MAKES amount has its own
   row and its own ✕; clearing the first leaves the second, which moves up.
3. **A cleared value something needs is asked about on Save, never refused**
   (*Save without servings?* · **Keep 4 servings** · **Save anyway**), as a
   MAKES edit that orphans a measure is today (ADR-0018 rule 4).
4. **A batch can be made on a day with no eaters** (option E). *Round up in
   Cook* (option D) is not built: E covers it.
5. **A jar is counted down, the way a leftover is** (owner, 2026-12-26). A
   dish somebody ticks takes its share; what was used outside the plan is put
   right by hand. The count is an estimate and says *about*. It warns when a
   dish needs more than is left, and never takes the jar off the shelf:
   **All gone** stays a tap.
6. **Every search field clears in one tap.**

## Approach

Two features, in order, each read before it is written. A build that predates
the readers casts `servings_base as num` and throws on a null, so **every
phone, and any web tab left open, must be on the release that reads one before
anybody clears Serves**. Phases 1 and 2 ship in one release: with two phones,
updating both first is a step a person takes, not a release.

### Phase 0 — search fields clear (built)

`AnsiSearchField` always shows its ✕ while it holds text; the `clearable`
flag only the Shop passed is gone. That covers the Library, Foods, both
pickers and *Add a leftover*.

### Phase 1 — read a recipe with no servings (built)

- Migration: `servings_base` drops `not null` and its default. The `> 0`
  check stays; a null passes it. No row is rewritten: a stored 1 may be a
  true 1, and the app cannot tell.
- `servingsBase` becomes `double?` through `Recipe`, `RecipeSummary`,
  `PlannedRecipe`, `CookSession`, `ComponentRecipe` and the feast's inputs,
  so the compiler finds every reader. No `?? 1` anywhere, the share payload's
  two included.
- **Scaling.** With servings, as today. Without, the scaler counts batches
  (`1 batch`), and the figure takes a typed amount in a unit MAKES states
  (`160 g` is 2 batches). `?servings=` is ignored for such a recipe.
- **Macros and cost** gain a stated basis beside *per serving*: see *Not yet
  ruled*. The whole-batch total is computed either way; an incomplete recipe
  stays incomplete.
- **Rows and chips** say `makes 80 g` where they said `serves N`, and nothing
  when neither is set. The picker and the Library alike.
- **A planned meal whose recipe has no servings** is a gap card on Cook, like
  *yield not set*, with **Set the servings ›**; the week's macros and cost
  count it as incomplete. It is never scaled by 1.
- **Feast** cannot scale such a dish: it is named and asked for its servings
  before a run starts. `feast_breakdown` is unchanged.
- **Share page**: the stepper counts batches, and the JSON-LD's `recipeYield`
  states MAKES or is left out. Rebuild `share_page.js` (`make share-bundle`).
- **Ask**: `recipe_lines` and `set_servings` say batches for such a recipe
  instead of reporting a serving count.

A sub-recipe line needs nothing: it resolves through MAKES and never read
servings.

### Phase 2 — write one (built)

- `withServings(double?)`; clearing is null, not 1. `withYields(List)` closes
  up, so clearing the first amount promotes the second.
- The header form's SERVES and MAKES as ruled, on the phone, the wide cells
  and the import review, which share `RecipeHeaderForm`.
- Import leaves Serves empty when the page does not print it, and *not
  printed — set it* goes.
- Clearing or setting Serves resets the count the recipe page is holding: it
  means servings before and batches after.
- The Save questions (ruling 3): Serves when the recipe is planned today or
  later; MAKES when another recipe's line needs it.
- Picking a recipe with no servings for a meal asks for them on the confirm
  sheet. Search still finds it; *Use up* and *Recent* do not suggest it
  (*Recent* does again from phase 4, when planning a week).

### Phase 3 — read a batch made ahead (built)

- A new synced table, `made_batch`: `recipe_id`, `batches` (> 0), `made_on`
  (a date), `gone_at`, and the usual household, timestamps and soft delete.
  Not `leftover`: that table counts portions, and has been read-only since
  migration 0061. RLS, the grants, the publication and both sync-rule files
  follow the existing pattern, with a pgTAP isolation test.
- **Cook**: a `made_batch` in the viewed week is a session on its day,
  scaled in batches, covering no meal. Its own sub-recipes and optional lines
  go through the same walk as any session.
- **Shop**: that week buys its ingredients. The week's cost counts them once,
  there.
- **Using it**: in `expandComponentDemands`, a line whose sub-recipe has a jar
  on hand on the parent's cook day raises no demand and is not walked. The
  parent's card says *Garam Masala, 2 tsp, from the jar you made on 6 Sep*.
  On hand means `made_on` is that day or before and it was not gone by then,
  so a past week still reads as it was cooked. An
  amount that could not be resolved is no longer a gap: there is a jar.
- **A jar past its shelf life is still on hand** and reads *past its date*,
  as a leftover does: nothing clears itself.
- Several jars of one recipe: the oldest in-date one is used first, and the
  next makes up the rest.
- **What is left** is derived: `batches`, plus a second synced table's rows
  (`made_batch_change`, one difference per correction, as `cooking_change`),
  less what the ticked dishes took. A dish still to come that finds too little
  says so on Cook and in the Shop's notes; neither makes nor buys the rest.

### Phase 4 — write one (built)

- *Add to a day* for a recipe offers **Make a batch**: how many, what the shop
  gets, and what it is good till. It leads for a recipe with no servings, and
  sits under the meal for one that has them.
- Cook's **Made ahead** section lists what is on hand, each with about how
  much is left (a tap puts it right), what is planned from it, and **All
  gone** with the `Done · Undo` toast.
- Ask's plan tools can make and finish a batch.
- A tour stop on *Make a batch*, and its release note.

## Not yet ruled

Defaults a lane may build; the owner can overrule them at the board pass.

- **The macro basis without servings:** per 100 g when MAKES states a weight,
  else per one of its unit (`per tbsp`), else for the whole batch. Millilitres
  and litres read per 100 ml, since one of either says nothing.
- **A new recipe opens with Serves empty**, not on 1.
- **A jar made and used on the same day** counts as made first.
- **A jar nobody confirmed making.** With no eaters there is no tick to prove
  it, so it counts from its day on. Taking it off the day removes it.

## Acceptance criteria

- [x] Every search field clears in one tap, tested on the shared widget and
      on the Library
- [x] A recipe saves, syncs, scales, shares and imports with Serves empty, and
      no surface prints a serving for it
- [x] Serves and each MAKES amount clear in one tap on the phone, the wide
      header and the import review
- [x] A planned meal of a recipe with no servings is a gap, never `×1`
- [x] A made batch is cooked and bought once, and a later recipe using it adds
      nothing to Cook or Shop until **All gone**
- [x] What is left goes down as dishes are ticked, is put right by hand on
      either phone, and warns on Cook and Shop when a dish needs more
- [x] pgTAP: a null `servings_base` is accepted, zero refused; `made_batch` and
      `made_batch_change` are household-isolated
- [x] The spec, the board's recipe page, editor, picker, Week and Cook views,
      and the generated schema are updated in the phase that changes them

## Decision log

- 2026-12-25 — the rulings above. Rejected: a recipe type, servings as a
  MAKES denomination.
- 2026-12-25 — phase 0 landed on its own: it depends on nothing here.
- 2026-12-25 — phase 1 built. A planned recipe with no servings is its own
  `MealGap` beside the component gaps, not a session with a null scale, so no
  reader can multiply by it. The Shop echoes it too: a meal that buys nothing
  must say so. A feast refuses to plan rather than leaving the dish out.
- 2026-12-25 — phase 2 built, to ship with phase 1 (owner's call). The MAKES
  rows live in the form, not the draft: a row blanked while it is retyped keeps
  its place, and only the ✕ closes the pair up. The plan sheet's Serves is a
  narrow write of its own (`saveServings`), before the meal is added. *Recent*
  hides a dish with no servings until something is typed.
- 2026-12-26 — phases 3 and 4 built together, after `v0.52.0` went out without
  them. A jar line's cost comes off the dish that uses it, or the week would
  pay for the spice twice. *Recent* offers a recipe with no servings when a
  week is being planned: it is how a batch is found. A phone on an older
  release does not know jars, so it cooks and buys for them as before.
- 2026-12-26 — the count added. The first build left it out: that was the
  agent's call, not a ruling, and the owner asked for it as the extension of
  leftovers it is. It relies on the ticks, so a household that does not tick
  meals sees a full jar. Correcting it is not one of Ansi's changes, because
  correcting a leftover is not either.
