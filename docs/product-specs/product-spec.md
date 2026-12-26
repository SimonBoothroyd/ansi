Shared, offline-capable recipe + meal-planning app for a two-person household. Better Paprika/Umami with a clean modern UI and light AI import.

---

## 1. Scope

**Core (v1):**
- Shared recipes, ingredients, meal plans, shopping lists across two users, offline-tolerant
- Controlled ingredient vocabulary (no free-text typos), expandable in-app, with macros
- Rich unit specification + conversion (incl. volume↔weight via density)
- Recipe books with **user-definable** sections; beautiful recipe pages with ingredient grouping ("for the sauce")
- Recipe scaling
- **Meal planning** — a single active **week** (plan → cook → reset), not a calendar; multiple meals per slot; per-meal eaters
- **Batch cook plan (derived)** — aggregates the week's meals by recipe and shows what portion size to cook; splits a dish into separate cook sessions when it's planned beyond its shelf life (or merges into one freezer batch when the recipe is freezable)
- **Recipe shelf life** — how long a dish keeps; drives batch splitting + freshness
- **Shopping list generated from the batch cook plan**, auto-aggregated, with per-ingredient provenance
- AI/deterministic import from webpage + photo, with ingredient matching
- **Food cost** — a price is an event (cents for a stated pack, at a store, on
  a date), and a recipe and a week read what their lines cost at the latest
  one, while the Shop reads the cheapest seen in 90 days; an unpriced line is
  named, never zeroed
- **Receipts** — the till strip is photographed, confirmed line by line and
  kept whole, so what was spent reads off the paper itself and every line on
  one is a price

**Stretch:** web UI · barcode-add ingredient · computed recipe macros in UI · variety/monotony warnings · package-size waste flags

---

## 2. Architecture — DECIDED

| Layer | Choice | Notes |
|---|---|---|
| App framework | **Flutter** | Android now, web stretch nearly free. Impeller = smooth 60/120fps. |
| UI components | **Forui** (shadcn-style, free/OSS) | Alt: shadcn_ui port, or Material 3. FL Chart (free) for macro charts. |
| Backend | **Supabase** (Postgres + Auth + Storage) | Free tier: 2 projects, 500MB DB. Put recipe photos in Storage, not the DB. |
| Sync | **PowerSync** | Bidirectional; local SQLite + offline upload queue; native Supabase integration. Free tier: 2GB synced/mo, 50 connections. Open Edition self-hostable if needed. |
| Auth | **Google OAuth** via Supabase Auth | Anyone added needs a Google account. |

**Gotchas:**
- Idle Supabase instances can have runaway WAL growth with PowerSync — set a smaller `max_wal_size` for a hobby project.
- Supabase free tier pauses after ~1 week idle; just resume it.

---

## 3. Sync model

Single shared household dataset; both members full read/write; everything scoped to `household_id`.

- **PowerSync handles the write queue** — app reads/writes local SQLite, syncs when online.
- **Conflict resolution** (implemented in backend): list contributions and recipes are independent rows, so concurrent *adds* union and never collide. Field edits = last-write-wins (fine for two trusted users). Deletes = soft-delete tombstones.
- No CRDTs / text-merge needed.

---

## 4. Core data model

The authoritative column list for every table is generated from the migrations
into [`../generated/db-schema.md`](../generated/db-schema.md) (`make docs`,
diffed by `make docs-check`). This section says what the tables *mean* and
which facts are load-bearing; where the two disagree, the generated file is
right.

### Household & members
- `household: id · name · week_starts_on · currency · cookbook_id · kitchen`
  - `week_starts_on` is the ISO weekday the household's week begins on
    (1 = Monday … 7 = Sunday, Monday by default). It decides which seven days a
    week **is**, so it is a household fact rather than a device one: two phones
    disagreeing about it would not disagree about a view, they would file meals
    into two different weeks. Set from the *This household* section of
    `/account`, and the phone only ever reads it — see *Meal plan* below.
  - `currency` is the ISO 4217 code every price in the household is in (USD
    by default, migration 0062). Money is integer minor units, so only
    two-decimal currencies are offered: USD, EUR, GBP, CHF, SEK, NOK, DKK,
    CAD, AUD. A figure prints under the currency's sign (`$3.49`, `€3.49`,
    `£3.49`, `CHF 3.49`), and under one unit as cents or pence where people
    say so (`77¢`, `77p`) and with both places otherwise (`€0.77`). A price
    field takes any offered sign at either end and a comma as the decimal
    point. It is chosen when a household is started and never changed:
    prices belong to the household, so a new code would only relabel them.
    *This household* on `/account` says it (`€ EUR · Euro`) and offers no
    way to change it.
  - `cookbook_id` is the household whose **cookbook** this one uses: its
    recipes, books and sections, ingredients, aliases and measures. It is the
    household itself, or the one it was started from, and never changes, so
    a cookbook is never split. Everyone in either household reads and edits
    all of it, and a week plans its recipes. Everything else (weeks, meals,
    shopping, leftovers, receipts, prices, members, currency, week start)
    belongs to the household.
  - `kitchen` is what is in this home's kitchen, for planning a feast here
    (migration 0065): its ovens, each with shelves and baking sheets to a
    shelf, and its hob rings by size. Null until set, from Account → this
    home → Kitchen or the first time a feast is planned here.
- `household_member: id · household_id · display_name · auth_user_id ·
  portion_factor · here` — the two named people. `eaters[]` on a meal
  references these. `portion_factor` is that person's usual portion (¼–3, ×1
  by default), set from the household roster on `/account`; it is what makes
  demand fractional. `here` says the person is in this household now: it was
  the last one they moved a phone to. A new meal lists the members who are
  here, in the add sheet and in Ask's proposals, so someone abroad is off
  Home's new meals and back on them while their phone is in Home for a visit.
  The server writes it; the roster says *away* beside someone who is not
  here. When nobody is here, a new meal lists everyone.
- `ingredient_price: household_id · ingredient_id · cents · pack ·
  measure_id · store · set_at` — a **base price** is the household's, in its
  currency, because shops in different countries charge differently. No
  price crosses between households. The
  latest live `set_at` is the price; setting one retires the last, clearing
  retires it.
- **A person is in one household and lives in one of its homes**
  ([ADR-0020](../decisions/0020-one-household-many-homes.md); the model:
  [households-and-homes](../design-docs/households-and-homes.md)). A
  household is its people, their shared food (recipes, books, ingredients,
  aliases, measures) and its homes; a home is where it cooks (weeks, meals,
  Shop, leftovers, receipts, prices, currency, week start). It has no name of
  its own and is shown by its homes (`Oak Road · Lisbon`). Account's
  *Household* section lists the homes as rows, `you live here` on one, and
  puts the household's acts behind the `⋯` on its header, one door each.
  Every door is online-only, and a refusal says why.
  - **Move.** A tap on another home's row moves you there. It waits for this
    phone's changes to upload, then re-syncs the home from empty behind the
    connecting screen. There is no confirm: moving back is another tap.
  - **Add a home.** A name and a currency (chosen once). It joins this
    household, so its recipes and ingredients are already there, and its
    weeks, Shop, receipts and prices start empty. You move there.
  - **Invite someone.** A code for the home you live in (`K7QM-3XPA`): one
    use, two days, and a new code retires the old one. The other person types
    it under *Join another household* (any case, dashes and spaces ignored).
  - **Start a new household** (a name and a currency for its first home, and
    the starter ingredients, sharing nothing) and **Join another household**
    (a code) each take you out of this one. There is no separate Leave or
    Delete. The confirm is ordinary, never red, and never says it can't be
    undone, because the server soft-deletes: *Leave Oak Road · Lisbon? Your
    name, your ticks and your place on its meals go. Its recipes, weeks, Shop
    and receipts stay with Sam.* When you are the last one in, it says
    instead *Oak Road · Lisbon will be deleted, with its homes, recipes,
    weeks, Shop, receipts and prices.* Each is one server call: the new
    household and the leaving land together, and a refusal changes
    nothing.
- **The household's own Claude key.** Recipe import, receipt scanning, label
  reading and Ask run on Claude, paid for by the household's own Anthropic
  key. Account → *Claude* (`/account/claude`) shows its status, synced from
  the household's `family` row as `set · ends in ab12`, `refused by
  Anthropic`, `out of credit`, `paste it again` or `none`; a field to paste a
  new key, which goes up once to `set-claude-key` and is never shown again;
  *Remove* (an ordinary confirm); and how to get a key. Any member sets,
  replaces or removes it; nobody reads it back. A key Anthropic refuses
  stores nothing: *Anthropic didn’t accept that key.*
  - **How to get one** is one widget (`shared/claude_how_to.dart`), its words
    written once: what the key pays for, how to make one in the Anthropic
    console, and to give it a workspace of its own with a monthly spend
    limit. The Claude screen embeds it; a Claude door opens it as a sheet.
  - **A Claude door with no key stays visible.** Each of the four (*Import a
    recipe*, *Scan a receipt*, *Read a label*, Ask) opens the how-to sheet,
    ending in *Set up in Account*, when the household's row says there is no
    key. Before that row has synced the door opens as usual and the function
    answers for itself.
  - **When a call fails because of the key**, every door says it in the same
    words, from the function's error code: *Your household’s Claude key was
    refused. Set a new one in Account.* · *…is out of credit. Add credit in
    the Anthropic console.* · *Claude is busy, or your Ansi workspace has
    reached its monthly limit. Try again in a minute, or check the limit in
    the Anthropic console.* ·
    *Ansi can no longer read your household’s Claude key. Paste it again in
    Account.* · *Your household has no Claude key yet. Set one up in
    Account.*

### Unit system (build FIRST — everything depends on it)
- Families: `mass`, `volume`, `count`, `imprecise` (pinch, dash, to taste)
- Canonical base: **grams** (mass), **ml** (volume)
- Within-family = fixed ratio table; volume↔mass = via ingredient `density_g_per_ml`
- Imprecise units: non-scaling, non-converting flag
- **Named measures** (step 7.6; basis-aware since 7.8/ADR-0008): a
  per-ingredient `Measure` ("1 potato, large = 299 g", "1 can (400 ml) =
  400 ml") bridges count↔**the ingredient's basis** via its stored
  `basis_amount` (denominated in `macros_basis`: g or ml). Crossing
  mass↔volume still needs the density, and a missing/invalid measure never
  invents an amount (a measure-quantified line stores `unit = 'piece'` as
  its honest count fallback).
- **Unit admission is per-ingredient and explicit** (ADR-0008, step 7.8):
  `ingredient.allowed_units` lists exactly what a line may *say*. Since
  [ADR-0014](../decisions/0014-all-to-all-admission.md) the derived rule is
  **all to all**: the whole basis family, always (yeast finally admits `g`,
  and `kg`, `oz`, `lb` with it), the whole other mass/volume family once a
  density exists (demoted below the measures in chip order), `piece` on a
  count row, and imprecise words only for the categories that earn them.
  There is no kitchen trim and no magnitude gate — the household prunes what
  it will never say, per row, in the flesh-out form — and `mg` is not a unit
  at all any more. Materialized at
  creation from `default_allowed_units()` (Dart mirror
  `defaultAllowedUnitSet` — shared test vectors), **editable per ingredient in
  the flesh-out form** (`/ingredients/:id`), and carried verbatim into the
  seed — which lists every row whose list overrules the derived one
  (`supabase/seed/README.md`, R4). Since
  [ADR-0009](../decisions/0009-density-unlocks-both-families.md) the density leg
  is ungated — a stored density unlocks the other family whatever the default
  unit's family, so "1 cup diced mango" is sayable on a piece-default row — and
  a density arriving after creation extends the list by trigger, wherever it
  came from. What we may *compute* is unchanged — totals still degrade honestly.
  A row's **default unit** is a different kind of fact — what the household
  counts the thing in — but it must still be one the row can *say*, so the
  chip row **offers only the sayable units** (`defaultUnitOfferFor`): the basis
  family always, the other mass/volume family once a density bridges it. The
  rest are named in one line under the row in the allowed-units note's voice —
  *tsp · tbsp · fl oz · cup · ml · l · pt · qt unlock when this row has a
  density* — rather than offered and then refused. `piece` is the exception
  that stays offered unweighed, because picking it is what opens the weight
  field.
  The **stored** default is always drawn, sayable or not: a default stranded
  after the fact — a basis flipped to per 100 ml under a `g` default, a density
  deleted under a `cup` one, a `piece` still unweighed — is the chip the person
  must move off. It renders as the selection *and* as stranded, is flagged on
  the line under the chips, and is **refused at Save**. The flag names the
  unit, the basis and both fixes — add a density, or switch to the basis
  family's unit — and the stored row is never rewritten silently.
- **An amount prints and parses as a kitchen fraction** (`formatAmount` /
  `parseAmount`, `core/units/number_format.dart`). Halves, thirds, quarters
  and eighths print as the **vulgar glyph**, tight against the whole — `½`,
  `⅔`, `1⅛`, never `1 1/8` and never `1 ½`. All nine glyphs are carried by
  every bundled face, and a structural test reads each font's `cmap` so the
  ruling cannot rot. A stored value within 0.0075 of a fraction IS it, so a
  figure already rounded on its way in reads back as what it was — `0.67` is
  `⅔`, `0.13` is `⅛` — while `0.26` stays `0.26`. Anything else falls
  through to the trimmed two-decimal rule. Reading back takes decimals with a
  dot or a comma, `2/3`, `1 1/2`, `1½` and the vulgar glyphs, and **stores the
  exact value** (⅔, not 0.67). A field that takes an amount therefore uses
  the TEXT keyboard: iOS's numeric pads carry no `/`, and a person typing
  `2/3` into one must be read. The portion count keeps its own rule (`¼ ½ ¾`
  glyphs, `formatFraction`), and a macro figure keeps its own (energy whole, a
  gram figure whole from a gram up and one decimal below it) — macros are
  label readings, not fractions.
- **The fraction is a kitchen unit's rule, not every unit's.** `g`, `kg`, `ml`
  and `l` are what a scale and a jug read out, and they read decimals:
  `213.5 g`, never `213½ g`; `1.5 l`, never `1½ l`. Cups, spoons, fl oz,
  oz, lb, pieces, named measures, servings and batches are said by hand and
  keep their fractions, as does a figure with no unit at all — a bare count,
  a part batch's portions (`1¾`). Which rule a figure gets is decided by
  `formatAmountIn(amount, unit)` (and `formatQuantityIn` for one that may be
  absent), off `Unit.isMetric`; every surface with a unit in scope prints
  through it, so the same number reads the same way wherever it appears.
- **A scaled amount is said as a cook measures it** (`kitchenAmountIn`,
  `core/units/number_format.dart`). Off its own servings, a recipe's lines,
  method chips and step portions round, for display only, to what a measuring
  set holds: a teaspoon to eighths (a ⅛ spoon reaches every one), a
  tablespoon to halves, a cup to quarters and thirds. When a spoon misses by
  more than 10%, or a cup by more than 15%, the amount steps down a spoon
  (`⅞ tbsp` is `2⅝ tsp`, `0.2 cup` is `3 tbsp`); of two equally near, the
  fewer spoons win. Below
  about a tenth of a teaspoon it is a `pinch`. A count or anything
  else said by hand rounds to quarters, thirds or an eighth, never to
  nothing (`0.44` onion is `½`). A scale and a jug read any number, so `g`
  and `ml` keep their decimals. As written, a recipe prints as written; the
  stored, summed, costed and macro figures always keep the exact value, and
  the Shop keeps its own whole-unit rule.
  **Only printing splits** — a grams field still accepts `2/3` typed into it.
- **Density is the single volume⇄mass fact**, entered as one sentence
  (7.8): "1 `[tbsp]` weighs `[N]` g" (`densityFromVolumeWeight`), with `ml`
  among the spoons so a known g/ml is typeable exactly. A volume-named measure label is therefore
  REDIRECTED into density entry — volume-named measures never exist, so the
  two facts can never disagree. Saving a density also extends the explicit
  `allowed_units` with the family it unlocks, in the same write.

### Ingredient
The column list is generated from the migrations —
[`../generated/db-schema.md`](../generated/db-schema.md), kept honest by
`make docs-check`. What the columns *mean*:

- **On screen a row is a *food*; a recipe's line is an *ingredient*.** The
  manager, a row's page and form, a planned bare item, the shop, receipts and
  the vocabulary picker say *food*. A recipe's lines, the line picker and the
  import review keep *ingredient*. Copy only: the table, columns, types and
  `/ingredients` routes keep their names ([plan 0058](../exec-plans/active/0058-foods-not-ingredients.md)).
- **Aliases are rows, not a column.** `ingredient_alias` holds the other
  names a household calls a row (`ingredient_alias`: `alias_text` as it was
  seen, `match_text` normalized, `source`; per household, soft-deleted like
  everything else). The matcher searches them beside the canonical name.
- **A row coined here states its category.** `/ingredients/new` keeps Save
  down until one is picked, in the form's own refusal voice, because a
  category decides two things a guess gets wrong: where the row sits in the
  shop walk (`core/aisles.dart` — uncategorised sorts ahead of every aisle,
  under *Other*) and which imprecise words it may ever say
  (`kImpreciseCategoryGates` — no category, no `pinch`, no `handful`). Nothing
  is defaulted to `pantry`, and a scan or a USDA pick does not fill it: the
  sources have no opinion the household's aisles would recognise. Rows that
  already exist without one stay saveable — the rule is about coining a row,
  not about editing one.
- **A typed name is tidied when the field is left, and the form says what it
  changed.** Every name a person writes in an editor — an ingredient's
  canonical name, a recipe title, a book or section name, an alias — is
  trimmed, has its runs of whitespace collapsed and loses a lone trailing `.`
  or `,` the moment the field loses focus, with Save as the backstop for a
  field that was typed in and never left. It is then Title Cased, small words
  excepted (`cream of tartar` → `Cream of Tartar`, `smoky bean stew` →
  `Smoky Bean Stew`, `desserts` → `Desserts`) — **one rule for every kind of
  name**, because a recipe title and a book name sit on the same shelves as an
  ingredient and reading as a label is what a shelf wants. What follows a
  comma is a qualifier and is left exactly as typed (`Chicken Thigh,
  boneless`). Only an alias is exempt, left as typed because the vocabulary
  stores aliases lowercase. Case is only ever *added* — `BBQ sauce` becomes
  `BBQ Sauce`, never `Bbq`. An
  ingredient's canonical name additionally gets **one suggestion**: a name that
  reads as a recipe line becomes the entry it was about (`chopped onions` →
  `Onions`, `2 cups flour` → `Flour`; a plural is a name, since the vocabulary
  keeps `Bay Leaves` and `Chives` as they are), using the same word classes the
  normalizer keys on. Case and spacing change silently; a changed *word* never
  does — the field prints `was “chopped onions” · keep the old word` beneath
  it, and one tap restores the typed name and stops the suggestion for it until
  it is edited again. It fires in editors only: **not** in the ingredient
  picker, not on method prose or line notes, not on shopping item names or meal
  labels, and never on a name a save left untouched.
- **A household's ingredient names and its aliases are ONE namespace**, keyed
  by `match_text` (`domain/name_namespace.dart`). A name that lands on one
  already there — a canonical name or somebody's alias, `Sauerkraut`,
  `sauerkraut ` and `Sauer-Kraut` being one name here — **refuses the save**,
  in the row's own words (*Already a food: Sauerkraut*) with that row as
  a door. A row is always saveable under the name it already has. A name that
  is merely *near* one is not refused: up to three rows surface under the
  pickers' `DID YOU MEAN` band, and on `/ingredients/new` a tap **asks** ("Use
  Sauerkraut instead?") before it pops the form with the existing row — the
  person resolved it, not the rule. Nothing renames onto an occupied name and
  nothing merges two rows. Detail:
  [`search-and-matching.md`](../design-docs/search-and-matching.md) §4.
- **An ingredient is retired only when nothing live names it**, and **a line
  whose ingredient is gone is shown and repairable.** The two halves are one
  rule. `ingredient_id` carries no `on delete` and a delete is a tombstone, so
  a retired row a line still names leaves the line pointing at nothing — and
  the readers that filter on liveness then drop it, which is a recipe silently
  one line short. So the retire is refused while a live line names the row, in
  the app's ⋯ menu (*Still used by 3 recipes (4 lines)*) **and in the database**
  (migration `0041`, so a hand statement at a SQL prompt meets the same rule
  with the same count). A line counts wherever a line lives: a recipe line, a
  bare-ingredient meal, a this-week swap. And where a line was already left
  broken, it reads with the row's **last known name** plus
  `ingredient removed · pick again` — muted, on the recipe page and in the
  editor, where the row opens into its card and `change ›` is the picker, so
  the line keeps its id.
  Nothing derives from a retired row: the macro total leaves the line out and
  names it, in the same voice a stub line is named. The same migration
  re-points what was already broken onto the single live row of the same
  `match_text` where there is exactly one, and leaves a line with no single
  twin for a person to pick — guessing between two live rows is not a repair.
- **`source_label` says which food the numbers came from, by name.**
  `source` holds a key — an FDC id, a barcode — and no screen ever prints one;
  `source_label` is what a person reads. A USDA pick stores that food's
  description alongside `source = usda_fdc:<id>`; a barcode scan stores the
  pack's brand and product name alongside `source = off:<barcode>`, and stores
  nothing where Open Food Facts named neither, because no label means the row
  says nothing rather than inventing a name. `source_score` is the USDA half of
  it — the query's coverage of the matched description, so the form can say how
  well the food fits the name typed. A scan is an exact-key fetch and carries
  no score, and a photographed label carries neither — a photo names no food,
  and the person had already named the row. Both are written offline-first, so
  the form and the lists print them with no network.
- `source` is **provenance, and it is load-bearing**: `seed` (the template
  vocab), `manual` (made through `/ingredients/new`, from the manager or a
  picker), `import_stub` (created at an import commit), `usda_fdc:<id>` (a food picked from the USDA search),
  `off:<barcode>` (a barcode scan), `label_photo` (a nutrition panel read off a
  photograph). Until 0029 a server trigger read it to
  decide whether a row was its business; **nothing matches to USDA on its own
  any more** (plan 0029), so a `usda_fdc:<id>` stamp always means a person
  picked that food. `seed` (whose density-less tail is audited, not
  accidental) and barcode rows (whose Open Food Facts provenance must not be
  overwritten by a USDA id) are safe by construction now rather than by a
  trigger's WHEN clause.
- `status = stub` → surfaces in the manager's stub band + honest macro math.
- **A macro panel is four required figures and an optional fifth.** `kcal`,
  `protein`, `carb` and `fat` are all-or-none — a part of a panel is not a
  panel — and `fiber` is stated or not, per row. A row without fibre is
  **complete**, the form's fifth field may be left blank, and the stored jsonb
  simply omits the key. Fibre alone is refused: it qualifies a panel rather
  than being one.
  - **A total states fibre only when EVERY figure behind it did**, at every
    scope — a line, a recipe, a day, a week. A fibre total short by an unknown
    amount is exactly the fabricated number invariant 3 forbids, so it is not
    shown; instead the lines that could not supply it are **named**, in the
    `not counted` grammar the imprecise and optional lines already use:
    `fibre not counted · 2 lines without it: Onion, Stock`. An unstated fibre
    is never an exclusion — the line is in the total, the denominator does not
    move, and nothing is flagged as needing a fix.
  - Where it shows: the macro line appends ` · 3 fibre` (spelled out — `F` is
    fat, and a sheaf where the line is dense), the recipe panel gains a fifth
    cell, and the day's and the week's own lines gain the same tail. Each
    appears only where the figure does; a blank one would read as a zero.
- **A panel that argues with itself says so, and blocks nothing.** One muted
  line under the macro fields, in the derivation's own slot, about what Save
  would *store*: protein, fat and carb all zero on a food that states calories
  ("the label's macros are all zero for a food with calories"), or a
  fibre-adjusted Atwater gap — `4P + 9F + 4C` with a stated fibre moved off
  the 4 and onto a 2 — that misses the stated energy by more than **both**
  150 kcal and half of it ("these numbers don't add up: about N kcal from the
  macros"). Both thresholds are deliberately loose: acetic acid and alcohol
  are not Atwater macros, so a vinegar and a glass of red wine break the
  arithmetic honestly, and so do a mineral raising agent and a high-fibre
  cocoa. It is advice — the dock owns the refusals, and a panel read off a
  label is the household's whatever the arithmetic makes of it.
- **Where the line is dense, the two fixed units are glyphs.** On a picker
  row, a recipe line's own macros, the week's strip and the ingredient page's
  read line, energy is drawn as a flame after its figure and fibre as a sheaf
  of wheat after its own; each carries the word it replaced to a screen
  reader, so nothing is lost to anyone who cannot see it. The words stay where
  there is room for them — the recipe panel's cells, and the form's field
  labels, where a person is typing into the slot the word names.
- **One rounding rule, and it is display only.** Everywhere a macro figure is
  printed — a form field's seed text, the derivation under it, a picker row,
  the recipe panel's cells, the week's strip — energy prints whole, and so
  does a gram figure of a gram or more; below a gram it keeps one decimal
  (`286`, `21`, `0.4`, `0`). Whole because nobody weighs the tenth of a gram
  of protein in a portion; the sub-gram decimal stays because an oat milk's
  0.42 g must not print as `0`.
  What is stored is untouched by it: a field nobody typed in saves the figure
  it was seeded with, so a row derived from a serving reverses to the label's
  own numbers exactly.
- **Macros are stored WITH the basis the label read them in** (per-100 g or
  per-100 ml — liquid labels read per 100 ml, and densities are sparse, so
  converting at entry can't be the design). A **barcode** scan has to work that
  basis out: Open Food Facts files both readings under the same `*_100g` keys
  and defaults `nutrition_data_per` to `100g`, so a gram reading there is the
  form's default rather than a claim. The mapper reads, strongest first, a
  `nutrition_data_per` that *names* ml, the net quantity printed on the pack,
  the conversion the label prints beside its serving (`0.25 cup (28 g)`),
  `serving_quantity_unit`, then OFF's own `en:beverages` category — and never
  implies a density from any of it. Consumers apply the aggregation
  doctrine: a line whose unit family matches the basis computes directly;
  cross-basis bridges only via density; otherwise the total is honestly
  `incomplete`. USDA prefill rows are per-100 g.
- **A US label is entered per serving, in the unit it prints in.** The macros
  section's third mode takes an amount and any kitchen unit (`g kg oz lb · ml l
  tsp tbsp fl oz cup pt qt`), and **the unit's family is the basis**: a mass
  serving stores per 100 g, a volume one per 100 ml, converted through the unit
  catalog alone — `2 tbsp` is 29.57 ml exactly, and no density is involved.
  The four fields hold the label's figures as printed and one muted line under
  them says what will be stored. Changing mode **clears** them: they meant per
  100, and reading them as per serving is how a right number becomes a wrong
  one. Nothing typed in the mode yet and what it cleared comes straight back,
  so a mis-tap costs nothing — but with **figures in and no serving under
  them the mode does not leave**: there is no derivation to put in their
  place, blanking them invites the label's serving column to be retyped as
  per 100, and carrying them across relabels it. The chips say the same
  sentence Save says about the same missing number, and the figures stand.
  A **scan lands in this mode whenever the label printed figures for one
  serving** — whether that was the pack's only column or the one it printed
  beside its per-100 one: the label's numbers are the fact and per 100 is the
  derivation. A serving with no figures of its own, or figures with no serving
  to divide by, lands per 100; a per-100 scan that named no serving at all is
  the one state the form says, unprompted, that the mode is there.
- **The serving is kept as the row's one `serving · 2 tbsp` measure**, so the
  reading posture prints the label's own line back — `190 kcal · 7P 7C 16F per
  2 tbsp` — by reversing the stored per-100 exactly, with the per-100 figures
  muted under it. A save that states a serving replaces whatever serving the
  row had; one that says nothing about it leaves it alone.
  - **It is stored as a measure and listed as none.** The reserved
    `serving · ` prefix (`domain/serving_measure.dart`) is what every list of
    measures filters on, in the read posture and in the editor alike: the
    serving is not a word the household coined, and it is stated in
    *Nutrition*, beside the figures it is printed per. **The unit picker does
    not offer it either** — a serving is the size a panel is printed per, not
    a size anybody cooks, plans or shops in. A line already saved on one keeps
    its chip, last in the row and flagged *not in filter*, labelled by its
    **size** — `serving (237 ml)`, the way `piece (110 g)` reads — so it stays
    re-selectable and is never rewritten.
- **A density is stated in the density sentence and nowhere else.** That
  sentence takes an amount now — "2 tbsp weighs 32 g", as a pack prints it —
  and the row **keeps the sentence as said** beside the `g/ml` derived from it
  (migration 0053), so it reads back the same way, `2 tbsp weighs 32 g ·
  1.08 g/ml`, on the fact sheet, the entry's headline and the reopened
  sentence. A density that arrived with no sentence (a USDA pick, the seed)
  is worked out in the row's own volume, else the cup, and rounded as a scale
  reads: `1 cup weighs 156 g · 0.66 g/ml`. When the
  row's serving is a volume, the sentence is offered that amount and unit as
  its left-hand side.
  - **A US serving line is a density statement, and both halves are kept.**
    "2 tbsp (7 g)" weighs one spoonful in one breath, but only the reading the
    row's basis is in can be its `serving` measure — so on a per-100 g row the
    spoon would be thrown away and on a per-100 ml row the weight would. The
    pack's line is kept verbatim beside the serving and read back for the
    density sentence, which is then offered **both** slots filled in. It stays
    an offer: nothing is written until the button is pressed
    ([ADR-0008](../decisions/0008-unit-admission-model.md) §2,
    [ADR-0011](../decisions/0011-one-save-one-write.md)), and typing over
    either half is the ordinary case. A serving with no volume anywhere —
    typed or printed — offers nothing, because what a millilitre of a gram
    weighs is not a fact.
- **The seed is the owner's household, exported.** `supabase/seed/snapshot.jsonl`
  holds one JSON object per curated ingredient — its columns, its aliases and
  its measures, each with the `source` stamp the row already carries — and
  `supabase/seed/scripts/gen_seed.ts` generates `supabase/seed_vocab.sql` from
  it. Nothing is re-derived: a density, an admitted unit, a kept measure, a
  borrowed piece weight are decisions somebody made in the app, on the row, and
  the seed copies them rather than mining them back out of USDA FoodData
  Central, Open Food Facts or FAO/INFOODS — which is what every row's `source`
  names instead. The counts are computed by the generator into
  `supabase/seed/counts.json` and never typed by hand. Most rows state a
  density; the handful that do not are honest gaps for a person to fill, not a
  pipeline that missed. The pipeline and the invariants it fails a reset on:
  `supabase/seed/README.md`.

### Ingredient measure (steps 7.6–7.8)
An `ingredient_measure` row names one countable thing and says what it weighs:
`basis_amount` is `> 0` and denominated in the ingredient's `macros_basis`
(g or ml, 0012), which is what lets a count bridge to the numbers.
- Per-household, synced, user-editable rows — households disagree about what
  "1 portion" is. An imported line lands on a measure the row **already** has,
  by exact label (`clove` → the `clove` measure); minting one from a printed
  "400 g tin" is a tap in the measures editor, never something the import does
  on a household's behalf. The starter set is the curated household's own
  measures, exported into the
  seed (`supabase/seed_vocab.sql`, per-row `source` provenance) and clones
  with
  the vocab at onboarding (backfill gated run-once by
  `household.backfilled_at`, 0011 — deleting your measures never resurrects
  them).
- **In-app measure editor (7.7; density entry 7.8):** authors
  `source = 'manual'` rows ("half can = 200 g"), **renames and re-weighs one
  in place** (the row is the tap target and the id is kept, so every line
  already pointing at it follows the correction), **reorders the list by
  drag** — the first row is the ingredient's *typical* measure, which is what
  fronts the chip row — soft-deletes unwanted ones,
  and sits beside the DENSITY entry ("1 tbsp weighs N g", which folds to
  `1 tbsp weighs 2 g · 0.13 g/ml · change` once the row states one).
  - **A measure a recipe still uses cannot be deleted.** The FKs carry no
    `on delete` and a delete is a tombstone, so the lines naming it would
    simply stop counting — dropped from the macro totals, degraded to a bare
    count on the shop. So the delete counts the lines first and refuses with
    something to act on: *2 lines still say it, in 1 recipe*, and a **Show me
    where** door listing every recipe that does. Both delete paths — the
    sheet's manage state and the flesh-out form — go through the one gate.
  Labels that merely name a volume unit are redirected into that density
  entry — density owns volume conversion. Provenance is shown humanized
  (USDA portion / borrowed / estimate / yours), never as raw machine strings.
  A curated `seed:typical` row reads **estimate**: the list's *order* is what
  says which measure is the typical one, so the word would have read as a flag
  on the row rather than as where the number came from.
  - **The editor reports intent; the host decides when it becomes a write**
    ([ADR-0011](../decisions/0011-one-save-one-write.md)). The same two
    widgets serve two screens with two persistence models, and neither is a
    flag on the widget: in the **quantity sheet** the host writes on tap and
    the verb is *Save*; on the **flesh-out form** the host adds to a draft,
    the verb is *Add*, and nothing reaches the database until one Save
    applies the row, its measures, its density, its piece weight and its
    aliases in a single transaction.
- **No unique label index** (0011, the shopping-entry doctrine): two offline
  devices adding the same label must never fail upload — duplicate live
  `(ingredient_id, label)` rows merge deterministically on read (oldest row
  canonical), and hidden duplicates still resolve by id from lines.
- `recipe_line_item.measure_id` / `shopping_list_contribution.measure_id`
  (nullable FKs) quantify a line in a measure ("2 × potato, large"); the
  quantity surface offers an ingredient's live measures as chips beside its
  honest unit set (`allowedUnitChoicesFor`).
- **A PIECE WEIGHT is a row fact, exactly as a density is**
  ([ADR-0015](../decisions/0015-piece-weight-is-a-row-fact.md)).
  `ingredient.piece_basis_amount` says what **one** of the ingredient weighs, in
  the row's basis unit; `piece_source` says where the number came from
  (`manual`, or *borrowed from &lt;label&gt;* where the seed copied a curated
  size — onion borrows `onion, medium` = 110 g). Density says what a volume of
  this weighs and unlocks the volume family; a piece weight says what one of
  this weighs and unlocks `piece`.
  - **`piece` is admitted iff the default unit is `piece` AND the row has a
    piece weight.** It is never offered on a row with any other default unit,
    and the form draws the weight field only while the default unit is `piece`.
    Setting the number unions `piece` in; clearing it strips `piece` out, the
    way clearing a density strips the units it granted.
  - **A `piece` default with no weight is a stranded default**, in the same
    class as a `cup` default with no density: the form draws the flag with its
    one-tap fix — *piece needs a weight. Enter one below or switch
    to g* — and **refuses Save**. Nothing is saveable as `piece`-default
    unweighed, and nothing at runtime has to decide what a `piece` meant.
  - **Measures are for every other count word** — a size, a fragment, a
    container (`onion, small` · `clove` · `can (400 ml)`). Nothing is named
    after the row, no measure is created on a household's behalf, and no row
    points at one. A row may honestly carry both: *an unsized onion weighs
    110 g* and *a medium onion is 110 g* are two statements, the first sourced
    from the second and free to diverge.
  - **A count converts like any unit.** The macro engine reads a `piece` line
    through the piece weight the way it reads a `cup` line through the density
    — no read-through rule, no "counted as" note on the line. (The shopping
    list still totals a count per unit — "2 piece" — as it always has; the
    weight is a macro fact, not a buying one.) A bare count on a row with no weight can only be a row created
    before this model landed; it reads `needs a piece weight`, and that marker
    opens the *ingredient's* form. One number fixes every bare count of that
    ingredient in every recipe.

### Recipe
A recipe is a title filed under a book and a user-defined section, with a
`servings_base` it scales from, a `favorite` flag, its ingredient groups and
its steps.
- **ingredient_group:** `name · line_items[]`
- **line_item:** `ingredient_id XOR sub_recipe_id · quantity · unit XOR
  recipe_measure_id · measure_id · optional (0025)` — a component line is said
  in a catalog unit or in one of the target recipe's own measures, never both
  (migration 0048).
- **recipe_measure:** `recipe_id · label · amount · unit · sort_order` — a
  recipe's own named amount (*a blob is 15 g*), offered only while the recipe's
  `makes` states that unit's family
  ([ADR-0018](../decisions/0018-a-recipe-measure-is-a-named-amount.md)).
- **feast_breakdown:** `key · recipe_id · servings · schema_version · model ·
  breakdown` — one recipe broken into a feast's tasks by the model, cached
  for the household under a hash of what it was read from (the recipe as
  sent at those servings, the schema version and the model), so an edited
  recipe misses and a cached one makes no model call. Written once, synced
  to every home of the household (migration 0064).
- Scaling = quantity × factor (imprecise units left as-is).
- **A recipe may say no servings** (`servings_base` null, migration 0073,
  [plan 0075](../exec-plans/active/0075-recipes-without-servings.md)): a
  spice mix or a mincemeat is an ingredient, not a meal. Nothing reads the
  null as 1. Its scaler counts batches (`1 batch`, `2 batches`) and also takes
  an amount of what it makes (`160 g` of one that makes 80 g is 2 batches);
  `?servings=` is ignored, and `?batches=` opens it at a cooking's batches. Its
  rows say `makes 80 g` where others say `serves
  4`, and nothing when it says neither. Its macros and cost are stated **per
  100 g** when it makes a stated weight, else per 100 ml, or per one of the
  spoon, cup or piece it makes, else for the **whole batch**. As a sub-recipe
  it is unchanged: a component is measured against MAKES and never read
  servings. Planned as a meal it is a named gap (see Cook), a feast with it on
  is not planned until it says its servings, and the share page's stepper
  counts batches, its `recipeYield` saying only what the recipe does.
- **An optional fact: `+` adds it, `✕` clears it.** A new recipe opens with
  neither Serves nor Makes said. Empty, each is a dashed button (`+ servings`,
  `+ grams, cups, pieces`); set, it is its control with an ✕ at the right, and
  the serves stepper's `−` still stops at 1. Each MAKES amount has its own row
  and its own ✕; clearing the first leaves the second, which moves up.
- **Clearing a fact something needs is asked about on Save, never refused.**
  Serves, when the recipe is planned today or later (*Save without servings?
  This is planned for Tuesday dinner…* · **Keep 4 servings** · **Save
  anyway**); a MAKES amount, when another recipe's line is measured against it
  (**Keep 80 g** · **Save anyway**). *Keep* puts it back and saves; dismissing
  goes back to the editor. A count the recipe page holds is let go when Serves
  is set or cleared: it meant servings before and batches after.
- **The scaler says servings, not a factor.** It reads `1¾ servings`, and
  the Method tab's bar `for 1¾ servings`; a multiplier like `0.44×` is the
  arithmetic, not a number a cook acts on.
- **The scaler steps to whole servings.** `−` from a part portion drops to
  the whole below it and `+` rises to the whole above (`1¾` reads `1` or
  `2`); from a whole each steps by one, never below one. The servings
  themselves are a door: tapped, they become a text field (a fraction needs
  the text keyboard) that takes `3`, `1 3/4`, `1¾` or `2.5`, kept to
  quarters on submit or when the field lets go; anything that is no
  servings leaves the scaler as it was. The header form's *Serves* stepper
  and the share page's stepper step the same way.
- **The page opens at a cooking's amount.** From Cook (a card's or a sheet
  row's title) or from a Week meal's title, the recipe page opens with its
  servings at that cooking's amount (`?servings=`, beside `?week=`): from
  Cook, the batch the title names — the first not cooked yet, else the last —
  as Cook cooks it, so *×1 whole batch* opens whole and a component at its
  batches; from a Week meal, the whole pot of the batch it belongs to, or the
  meal's own portions while no batch covers it. A batch made ahead, and any
  cooking of a recipe that says no servings, opens at its batches
  (`?batches=`), from Cook and from its Week row. The amount is set once on
  arrival; the stepper and Ansi move it as ever. Opened any other way (the
  Library, search, a back-link) the page opens at `servings_base`.
- **Optional lines (plan 0025, D6a/D6b).** `optional` is a stored fact about
  a line — "lime, to serve (optional)" — not about its amount: the page
  still prints `1 lime`, with a muted `optional` tag after the note in the
  stub badge's voice. It is seeded from the extractor's flag at import and
  set from **the line card's flag row** — which leads that row on every
  expanded card, in the editor and at review alike, matched or not, and reads
  the line rather than the raw extraction. The quantity/unit sheet keeps its
  Optional switch only where the host has no card to carry it (the week's
  variant editor); on a recipe line the toggle is the one door. It rides a sub-recipe component line as it rides an ingredient
  one, and the seam names the sub-recipe's title where it left. Its only
  effect is on what a
  TOTAL covers, through one seam — `effectiveLines(lines, overrides:)` —
  that every derivation runs over: the macro summary and the shopping list
  leave the line out **and name it where it left** (an `OPTIONAL · Lime,
  Coriander` row under the panel, beside the imprecise one; on Shop it
  is simply absent: the choice is the recipe's, and the Shop never says
  optional), never a silent drop. **The cook plan honours the flag through the
  same seam**: an optional ingredient line changes nothing there — a batch is
  a batch whether the lime comes — but an optional sub-recipe component is
  only cooked when the week includes it, because a sauce nobody is making is
  a pot nobody is washing. A recipe whose
  every line is optional summed nothing and refuses, like an all-imprecise
  one. **A planned week may overrule the recipe** through the same seam:
  `effectiveLines(lines, overrides:)` applies that week's variant *first* — a
  line ticked back in, left out, swapped, re-amounted or added — and hands
  back what is left with `optional` cleared on anything the week already ruled
  on, so a second pass changes nothing. A caller holding no week passes no
  overrides and reads the recipe as it stands.
  - **Optional has two owners, and each decides where the question comes
    up.** The recipe says *may be skipped* — the author's claim, from import
    or the editor, and the only place the flag itself changes. The week says
    *this time, yes* — the cook's claim, the `include` row. On the recipe
    page **a week owns** (opened from a week that cooks it, as a dish or as
    another's sub-recipe, or from *Add to plan*) each optional line stays an
    ordinary row in its own group and order, amount on the left, quoting each
    step that uses it under the name (`stepUsesOf`, off the method's chips;
    its note alone where no step links it). The word **optional** at the
    row's end is the switch: outlined with ＋ while left out, on the herb
    ground with ✓ once in, and a row left out greys. Not a checkbox, which on
    this page reads as done. One pick answers for every line of that
    ingredient.
    The method greys what was not picked, with no amount. From the Library
    the tag is a tag: with no week there is no decision, and nothing is
    written. A household that always wants the lime
    unticks optional in the editor — for them it is not optional; there is no
    third "usually yes" state.
- `favorite` is the household-shared curated shortlist behind the recipe
  picker's Favorites tab; marked from the recipe page's header menu.
- **Per-serving macro summation (step 7.7, pulled from step 9):** pure-Dart
  `summarizeRecipeMacros` sums line items × vocab macros honouring
  `macros_basis` (measure lines via grams); ANY stub / unbridgeable line —
  and a recipe with no lines at all — renders the whole summary honestly
  `incomplete` — no partial total ever shows as the recipe's macros, and an
  empty sum never shows as ~0 kcal. Feeds the
  picker rows **and the recipe page's per-serving macro panel** — step 9
  shipped that panel off this same summation, so the two surfaces cannot
  disagree.
  - **The walk keeps both halves.** Every line that joined is recorded with
    what it contributed (`RecipeMacroSummary.lineMacros`, keyed by line id)
    beside the notes naming every line that did not, so a surface printing a
    figure per line reads the sum rather than converting anything a second
    time. The recipe page's `⋯` menu toggles that on — **`Show line macros`**,
    off by default, held for the session and never persisted — and prints
    each line's own `197 kcal · 2P 3C 20F` under its name — protein, carb,
    fat, the panel's own order, one size down. These are the line
    *as displayed*, so unlike the per-serving strip they **do** move with the
    servings scaler. A line the total is waiting on prints its reason
    instead of figures, in `incompleteLineNote`'s exact words — never a
    zero. A line out by rule (a handful, an optional line) prints nothing.
    A folded multi-use row prints what its weighed uses add up to, passing
    over a use out by rule exactly as the total does (20 g of garlic and a
    handful read as the 20 g); a use the total is waiting on leaves the row
    no figure, so a partial is never shown. Cost folds the same way. A line
    whose amber marker is already printing that reason does not print it
    twice.
  - **The refusal NAMES its causes** (plan 0024 seam D5). The count line the
    picker rows print is kept verbatim, and under it the panel lists the
    lines the total is waiting on — `Dragon fruit · needs a piece weight`,
    `Tofu · stub` — capped at four with `+N more`, each one a door
    to the fix its reason implies; `needs a piece weight` opens the
    **ingredient's** form, because the missing number is the row's, not the
    line's. The same reason is drawn **in place** on the
    ingredient row, in the import review's amber, because it is the same
    claim: *this line is why a number is missing.* One helper
    (`incompleteLineNote`) gives every reason one wording, so the panel, the
    marker and the picker row are one vocabulary. Nothing new joins any
    total; the refusal just stops being anonymous.
  - **Imprecise lines never gate the total** (seam **D6**). `to taste`,
    `pinch`, `dash` and `handful` are unweighable BY NATURE — no measure and
    no density turns a handful into grams — so they are excluded **by rule**,
    the total is shown, and the exclusion goes **unnamed**: no row under the
    panel, no note on the line, in Macros and Cost alike. There is nothing to
    fix, so naming it only reads as something missing (the owner, 2026-10-30:
    *"I don't want to show missing macros for handful or dash"*). The
    optional lines keep their `OPTIONAL` row, and Ask still knows what a
    figure left out.
    Invariant 3 holds: nothing is invented (a handful contributes zero
    because zero grams of it were claimed, not because a number was
    guessed). The imprecise family is
    already excluded everywhere else on purpose — `convert` refuses it,
    `scale` leaves it alone — so the macro engine treating the same word as a
    fixable defect was the outlier. **One guard:** a recipe whose lines are
    *all* imprecise summed nothing and still refuses (`nothing weighable
    yet`), the same shape as `no ingredients yet`. If a household ever wants
    a handful weighed, the answer is a **measure** on that row
    (`handful ≈ 25 g`, with provenance), not an engine special case.
  *Reality check:* this rule is only bearable because the seeded vocabulary
  states a density on all but a handful of its rows, so most real recipes read
  as numbers. The rows that still cannot bridge are an honest tail for a person
  to fill in — the `incomplete` they produce is the rule working, not the rule
  misfiring.

#### The method (step 8 tokens · the 0022 editor)

**One shape.** A step is an ordered list of tokens — plain text, `ref` chips
pointing at line items by id, `timer`s, and a step's own `amount`s
([import spec §4.6](./import-and-matching.md) is the frozen contract). Since 0022 the editor **writes that shape for every
recipe**, a chip-less step being one text token; the plain `steps: List<String>`
is write-never, read-legacy. The recipe page, the import review screen, the
editor's preview and cook mode therefore all read one method model through one
renderer (`method_step_text.dart`) and one fold (`foldMethod`).

**A timer token is also a timer.** On the recipe page its chip starts a kitchen
timer at the middle of its range (`20–25 min` runs `22:30`) and shows the count
in place; elsewhere it is inert. Nothing about a running timer is stored in the
recipe or synced — see [`features/timers`](../../app/lib/features/timers/README.md).

**A step's own amount scales.** Something a step measures that is no line
(*fill one empty can with water*, *4 tablespoons of the pasta water*) is an
`amount` token: its words as written, a figure (or a range), and the word it
counts. At the recipe's own servings it prints its words as written; scaled,
it prints the scaled figure in its word, rounded as a cook measures it exactly
as a line's amount is (`⅞ cup`, `1 can`), in the small mono pill an
ingredient chip's amount wears, with no name beside it. The step's own word
agrees with its figure (`2 mugs`, `½ can`, `1 tablespoon`), while a catalog
label stays as a chip prints it (`2 cup`); from half a cup a spoon amount is
said in cups (`12–15 tbsp` is `¾–1 cup`); a vague word (`a handful`, `a
pinch`) never scales; and an amount with no word changes only the number in
its words (`3 eggs` → `¾ eggs`). It is never bought,
costed or counted: no line, no Shop row, no macro. A token kind a build does
not know reads as its words, so a step a newer build wrote never stops an
older one opening the recipe. Import never marks one; the cook does, with
*To amount* or *＋ amount* in the method editor.

**The editor's document is text plus ranges.** A ref's `label` already *is* the
word standing at that position, so a token stream flattens to exactly the
sentence a human would type with one range marked: `toDraft`/`toTokens`
(`recipes/domain/method_draft.dart`) are inverses, byte-identical over the
sausage-sliders gold. A chip is a styled range, never a widget in the field, so
caret, selection, IME and backspace behave normally — and **typing inside a chip
demotes it**: the word stays, the link goes.

**A chip is made by selecting text and saying what it is.** Highlight a run,
and the selection toolbar offers *To ingredient* (the line picker, over this
recipe's own lines), *To amount* (a number and its word, seeded by reading
only the selected substring: `one empty can` is 1 `can`; the words stay as
written) and *To timer* (a stepper, seeded by parsing only the selected
substring). With no selection the step's *＋ ingredient*, *＋ amount* and
*timer* buttons insert one at the caret, and a tap on an amount reopens its
sheet; changing its figure rewrites its words to match. The selected words become the chip's word verbatim.
**Nothing scans prose on its own** — auto-chipping typed text would be
ADR-0004's render-time matching in a different hat.

**When a chip shows its amount:** *the first time a step calls for something,
its chip shows the amount; after that it's the same stuff, so the chip just
names it* — with a switch on any chip to override. The rule is computed for a
hand-made chip and taken from the extractor for an imported one (§4.6 records
the positional heuristic as brittle for imports); a step-named portion always
shows regardless, because that number is transcribed from the page. The switch
changes **display only**: no quantity is invented, moved or summed by flipping
it.

**The substitution invariant:** *a chip never names something the recipe does
not contain.* Tapping a line's identity re-points it while **keeping the line's
id**, so the chips survive; every chip referencing it then takes the new name,
the affected steps are flagged for that sitting, and `was "sausage" · keep the
old word` is one tap. Prose is authored and is never rewritten — only labels
are, and only visibly.

**A new word arrives in the old word's case** (`chipWord`). A name is stored
Title Case and a sentence usually is not, so the word being replaced decides:
lower-case in, lower-case out (`Olive Oil` → `add the olive oil` — **every**
word of the name goes down, not just the first), a capital keeps a capital and
touches nothing after it (the stored name already is capitalised), and an
ALL-CAPS word of more than one letter shouts the whole name. A word carrying a
capital *after* its first letter is a shape somebody meant and stands whole —
`BBQ sauce`, `pH buffer`, `McIntosh apple`. A plain leading capital is not that
evidence, because the vocabulary stores every name Title Case: `Aged Parmesan`
reads `aged parmesan` mid-sentence. A chip being *made* has no old word, so its
position decides instead: the stored name as it stands when it opens the step,
lower-case anywhere else. Case is all that is fixed —
pluralising a swapped-in name is not attempted. Removing a referenced line asks first and leaves each
chip's word as plain text, and `save()` prunes dangling refs regardless: **a
saved method never refs a line the recipe does not have.**

**A chip's label is the printed word, and it wins over the line's name.** A
labelled chip never looks its line up to render: the step says `salt` over a
`Kosher salt` line and `aioli` over `Romesco Aioli`, because the prose is what
someone wrote. What a chip takes from its line automatically is the
**amount**; the word changes only through the visible, one-tap-undoable
relabel above, and never on a quantity, unit, measure or note edit.

**Convert to plain text** (the METHOD header's `⋯`) is the one lossy act and
the one-way exit: each step keeps its own prose byte-identically, only the links
go. There is no re-chip — tokenization happens only inside the import call.

### Recipe book & sections
`book: id · name · sort_order · deleted_at` · `section: user-defined label`
(NOT a fixed preset enum).
- v1 assumption: a recipe lives in one book. (Multi-book many-to-many = open question, low priority.)
- Books are renameable, reorderable and soft-deletable off those columns —
  Library v2 needed no migration. **A book is a shelf, not a container:**
  deleting one never cascades to its recipes.
- Which books are **folded shut is deliberately not a column.** It is a viewing
  preference, kept per device in `SharedPreferences`
  (`ansi.book_collapsed.<id>`, swept on sign-out with the other device-local
  keys). Syncing it would mean one member's tap folding the other's screen
  mid-scroll under last-write-wins.

### Meal plan (week-based) — the INPUT
- `week_plan: id · household_id · week_start_date · label`
  - `unique (household_id, week_start_date)` — **many weeks per household are legal**, one row per week, created lazily on a week's first meal. Nothing is written by *looking* at a week.
  - **A week is addressed by the date of its own first day**, and `day_of_week` is the **offset from that key**, 0..6 — never a calendar weekday. Which day that is belongs to the household (`household.week_starts_on`), so `week_start_date + day_of_week days` is a meal's real date under any start day, and one pure value (`core/week_shape.dart`) resolves a date into a week, a week into seven labelled days, and an offset into the day it names.
  - **Changing the first day moves every week the household has planned.** The owner shops and plans on Sunday, so the week shopped for on a Sunday has to contain that Sunday's dinner; under a Monday key it belonged to the week that was ending. The flip is one server transaction (`set_household_week_start`) that re-keys `week_plan`, re-points every `plan_entry` by its own calendar date, carries the shopping ticks with their week and moves a variant only where its recipe left. Nothing is deleted and no meal changes date — only its address. It is **online-only** for exactly that reason (the same shape as the online-only match engine, ADR-0004), and residue-driven per week, so running it again is a no-op and running it after a meal queued offline repairs that week.
  - **A week is a position, not a singleton** (week redesign, D2). The app holds a *viewed week*, defaulting to the one containing today; the header names it (`This week · 31 Aug` / `Next week · 7 Sep` / `Last week · 24 Aug` / `Week of 14 Sep`) and steps through it. Unbounded in both directions; a past week is **editable, not locked** — nothing downstream corrupts, and every rule about *when* a week would lock is wrong for someone catching up on a Tuesday. There is no calendar and no month view, and "archived" is prose, not a column.
  - **Cook and Shop derive from the VIEWED week** (D3), not from the week containing today: you plan next week on a Sunday, so you must be able to cook and shop for it on a Sunday. There is **one** viewed week (plan 0025 D7a): changing it on any tab changes it on all three, and the week switcher is the **only title** of all three tabs (D7c — no "Batch cook plan" / "Shopping list"; the lit tab in the bar says where you are, which is why its selected state steps to herb-deep, D7d). The switcher's herb dot and its "This week" item are how a derived tab says which week it shows and offers the tap home; "Copy last week into this one" is a Week write and appears only on the Week screen's menu (D7b). Each tab's menu speaks in its own derivation — meals · cooks · items — for the week it has on screen.
- `plan_entry: id · week_plan_id · day_of_week · meal_slot (user-definable) · recipe_id · ingredient_id · label · macros · quantity · unit · measure_id · eaters[] (→ household_member ids) · portions (nullable override)`
  - You just say *what you want to eat* per meal — no batch/leftover thinking here.
  - **Multiple entries per (day, slot) allowed** → different breakfasts, office-lunch-for-one, etc.
  - **A meal is a recipe, a bare ingredient, or one eaten out** (migrations
    0033 and 0045) — exactly one of the three, never two and never none, the
    same XOR `recipe_line_item` has worn since 0017. Something you simply
    *eat* — a protein bar, a yoghurt, an apple — is planned as itself rather
    than dressed up as a one-line recipe; something eaten OUT is planned as
    the words it is. The `snacks` slot either usually sits in cost no
    migration: `meal_slot` was already free text.
    - An **ingredient** entry states the amount of ONE portion
      (`quantity` + `unit`, or a `measure_id` — "1 bar" — with `unit` holding
      the honest count fallback), set with the same quantity sheet every other
      amount in the app uses, opened filled in with the ingredient's usual
      amount — the last meal of it, else one of its word for one (`1 pot`),
      else one piece — and empty only when there is none of those. The
      amount columns are refused on a recipe entry, whose amount is its
      `portions`; `quantity`/`unit` are both-or-neither, and an entry that
      states no amount is a real state the surfaces name (`no amount`) rather
      than a number anything guesses.
    - It **carries eaters and multiplies** like any other entry — multiple
      people can have the same snack — so `eaters[]`, `portions` and the demand
      rules below are unchanged.
    - A meal **eaten out** states its `label` — the words, which are the whole
      of it — and optionally the `macros` of ONE portion, as stated: the
      vocabulary's `{kcal, protein, carb, fat}` shape with its optional
      `fiber`, per portion rather than per 100 of a basis, typed on the same
      keypad the ingredient form uses. Null macros mean **not stated**, never
      zero. Nothing is minted for it anywhere — no recipe, no vocabulary row,
      no measure — and it opens no page, because there is nothing behind the
      words. It reaches the week through the picker's **third answer**, offered
      only when the typed words match no recipe and no ingredient: *note it —
      "Office lunch" · not cooked, not bought*.
    - **Every derivation branches on the KIND explicitly** (`PlanEntry.kind`);
      a null `recipe_id` never means "skip", and a `switch` over the three is
      checked for exhaustiveness by the compiler. Week macros weigh an
      ingredient from the vocab row's per-100 numbers through the same
      basis/density matrix a recipe LINE uses — a stub saying so in a stub
      line's exact words — and weigh a meal eaten out from its stated figures,
      naming it `macros not stated` otherwise and moving the day's denominator
      rather than counting it at zero. **The cook plan ignores** both — nothing
      about either is cooked, so neither opens a session or joins a batch.
      **The shopping list includes the ingredient**, which is why that
      derivation walks the week's *entries* and not only its cook sessions, and
      **buys nothing** for a meal eaten out. Copy last week carries every kind
      whole, and each fills its slot, so the day's next add opens on the slot
      after it.
    - On screen it is **visibly not a recipe**: no shelf-life chip, no batch
      hint, no recipe door (its title opens the *ingredient* page), and its
      amount where a cook marker would be. The add door is **one** door — the
      planning picker gained a Foods section, the way the editor's line
      picker gained "Your recipes" — because a cook should not have to know,
      before searching, whether the thing they want is a recipe.
  - **Demand for an entry, in three rules** (`demandPortions`): the
    whole-number `portions` override wins when one is set; otherwise demand
    is **Σ of the eaters' `portion_factor`** — so a 1 and a ¾ eater want
    `1¾`, not `2`; and an eater the roster no longer holds counts as one
    portion, exactly as the head-count did. Demand is a `double` and is
    printed as a fraction everywhere, never rounded.
- `meal_eaten: id · household_id · plan_entry_id · member_id · eaten_at`
  (migration 0055, plan 0054)
  - **A member saying they ate a planned meal**, and when. Written only by
    that member — the server compares `member_id` with `current_member_id()`
    — and read by the household. An untick sets `deleted_at`; duplicate
    offline ticks merge on read, oldest canonical. Ticking **never edits the
    plan**: `eaters`, `portions` and the batch stay what was cooked and bought
    for. A tick from someone no longer among the eaters is kept but not
    counted.
  - **The phone knows who it is** from the access token's `member_id` claim,
    injected by the same hook as `household_id`; `auth_user_id` still never
    leaves the server.
  - **A person's share** of a meal is `memberServings`: their
    `portion_factor`, or a `portions` override shared out by the eaters'
    factors — the lens's rule, used for eaten figures too.
- `plan_entry.instead_of` (migration 0056, plan 0054) — **what a member had
  instead** of a planned meal: an ordinary entry of any kind, eaten by that
  one member, naming the meal it replaced. It is **never planned**: the week
  hangs it off the meal it replaced (`PlanEntry.had`, by member) rather than
  listing it, so macros, cost, the picker, Ask and a copy all pass over it,
  and the cook plan and the shop read `instead_of is null`. It counts only in
  what its member ate. A member either ate the meal or had something else:
  setting one takes back the other. A substitute is timed by its
  `created_at` on the meal's day until its member changes the time, which
  writes a `meal_eaten` row on the substitute itself.
- `cooking: id · household_id · recipe_id · label · made · place · since ·
  gone_at` (migration 0061,
  [plan 0062](../exec-plans/active/0062-leftovers-remembered.md)) — **one
  pot, remembered**: a recipe or the household's own words (exactly one).
  It is born at the first tick on any of its meals, or the first pick from
  it, under a fixed id (its group's first meal, so two phones compute the
  same one; the connector uploads a birth as an insert that leaves a row
  already there alone). `made` is fixed at the first tick (null: the live sum
  of its meals' portions). `place` and `since` are set only on food said by
  hand. Whether it was cooked, and on which day, is read off the live ticks
  every time, so an untick writes nothing. `gone_at` says it went off: its
  fridge part is gone for good, and its freezer part too unless still in
  date that day.
- `cooking_change: id · household_id · cooking_id · fridge · freezer` — **a
  correction**: portions added to (or taken from) each shelf. The stepper
  writes the difference; Freeze and Froze it move the fridge box (−n, +n);
  Undo soft-deletes the row. A table, not a column, so two phones' offline
  corrections both apply.
- `plan_entry.cooking` — **the cooking a meal eats from**: its own group's,
  or one it was picked from in another week. A linked meal is bought and
  costed only in the cooking's buy week (its earliest meal's). *Cook fresh
  instead* clears it; a move keeps it; a copy of the week does not carry
  it.
- `feast: id · household_id · week_plan_id · day_of_week · meal_slot ·
  name · eat_at · eaters[] · guests · cooks[] · scale_to_recipe_id`
  (migration 0065, plan 0070) — **a meal of several dishes, cooked from one
  plan.** Each dish is an ordinary meal with `plan_entry.feast_id`, so
  shopping and Cook read it as any meal, at the feast's slot, eaters and
  servings; the Week draws the feast as one row. A cook is a member
  (`{member_id}`) or a guest by name (`{name}`). Every dish is made for the
  same whole number: everyone eating, or the Scale to recipe's own
  servings.
- `feast_plan: id · household_id · feast_id · plan · setup · fingerprint ·
  clashes · spent_usd · planned_at · planned_by · planning_member_id ·
  planning_device · planning_started_at` — the feast's saved plan, one row
  per feast (its id derived from the feast's, so two phones write one row):
  the plan, the setup it was checked against, a fingerprint of what it was
  made from (each dish's breakdown key, the time, who cooks, the kitchen),
  the clashes kept by *Use it as it is*, and what it cost. The `planning_*`
  columns say a phone is planning it now. The conversation itself stays on
  that phone.
- `feast_tick: id · household_id · feast_id · task_id · plan_planned_at ·
  ticked_at` and `feast_nudge: id · household_id · feast_id ·
  plan_planned_at · minutes · kept[] · nudged_at` (migration 0068), and
  `feast_start: id · household_id · feast_id · task_id · plan_planned_at ·
  started_at` (migration 0072) — **a feast being cooked.** A start is
  something put in, on or begun, and its timer runs from it; a tick is a task
  done. Each is one row per feast and task (its id derived from both, so two
  phones write one row), undone by a soft delete; anyone in the home taps any
  step. A nudge is what one tap cost dinner: the minutes everything not yet
  started slid by, and the tasks it kept where they were, under an id derived
  from that tap. Every phone replays them over the saved plan in order. All
  name the plan they were made on by its `planned_at`, so a plan made again
  starts clean. None merges into `feast_plan`.
- `feast_edit: id · household_id · feast_id · plan_planned_at · changes ·
  serve_at · edited_at` (migration 0072) — **the plan changed by hand.** One
  row per change: the tasks as they now are (null: taken out) and, when it
  moved, the time dinner is at. Replayed in order over the saved plan, before
  the starts and nudges.
- `feast_extension: id · household_id · feast_id · task_id · plan_planned_at
  · minutes · extended_at` (migration 0070) — **a feast timer given more
  time.** One row per *+1 min* (or −1 min), never edited: the minutes added
  to that one job, start unmoved. Every device and the server's ring add
  them up for the plan the row names, so the timer ends later everywhere.
- `push_device` (migration 0070) — **the devices a push reaches**: one row
  per signed-in phone or browser, against its person, with *Ring on this
  phone* as `rings`. Made by an RPC, never inserted by a client, and synced
  without its token.
- `plan_entry.leftover_of`, `plan_entry.from_leftover`, `leftover` and
  `batch_leftover` (migrations 0057–0060) are **read-only**: migration 0061
  copied them into cookings and links, and the app's one-off carry-over reads
  them once per launch. They are dropped one release later.
- `week_recipe_line_override: id · household_id · week_plan_id · recipe_id ·
  recipe_line_item_id (null only when the row ADDS a line) · action (include ·
  exclude · replace · add) · ingredient_id · sub_recipe_id · quantity · unit ·
  measure_id · recipe_measure_id (0048) · note · sort_order` (migration 0040)
  - **A recipe cooked differently for ONE week.** The row is a **delta**
    against a recipe line, never a copy of the recipe: a swap, an amount, an
    addition, an exclusion, or an optional line ticked back in. The recipe is
    untouched, so the Library, the recipe page and every other week read
    exactly what they read before.
  - **One variant per (week, recipe)**, all days of that week. A cook session
    is one pot, one scale, one line set, so two meals of the same dish in one
    week that disagreed about what goes in could not share it.
  - **A meal is read by the week that cooked it.** A meal from another week's
    pot (`PlanEntry.cookedInWeek`: the week its cooking is bought in) takes
    that week's variant in the Week's figures, Health and Ask; food bought in
    no week takes the recipe as written. This week's variant cannot reach
    either, so such a meal's title opens the page on the cooking's week (none,
    for food bought in no week), its sheet offers no *edit for this week*, its
    row never says it is edited, and a week that only eats a dish from a pot
    offers no switch on its page.
  - **Amounts are absolute, never a factor.** The recipe moving 400 g to 500 g
    later leaves that week at the 400 g somebody asked for.
  - The **shopping list is where lines meet the week**, so it is where the
    variant joins: the derivation runs the week's overrides through
    `effectiveLines` before it expands a session, and names what the week left
    out in a note. An optional line nobody picked is not a note and not a
    row: it is absent. **A picked one is an ordinary line of the list**, and
    its provenance says nothing about having been optional.
  - **Optional is chosen in the recipe.** *Add to plan* carries one line,
    *2 optional ingredients · Choose in recipe*, into the recipe page
    (`?choose=`). Done returns to the sheet, which names the picks, and Add
    writes them. A meal's title on the Week opens the same page afterwards.
    No planning sheet holds a tick.
  - **A pick is no edit.** *Edited for this week* and every count of changes
    beside it mean swaps, amounts, additions and leave-outs (`editsOf`).
  - **A copy of last week carries the ticks** and leaves the edits, which it
    names. A meal from a pot brings the ticks it was cooked with, a dish's
    sub-recipes bring theirs, and what the target week already says stands.
  - The **cook plan reads the week too**: the component graph is filtered
    through `effectiveLines` per (week, recipe) before any demand is derived,
    so an optional sub-recipe cooks only where the week ticked it in and one
    the week left out cooks not at all.
  - `sub_recipe_id` is a column and not yet a door — a **swap** of one
    sub-recipe for another stays suppressed (the filter rules on which lines
    the week cooks; it does not re-target them). The line picker suppresses
    its "Your recipes" section in week mode.
  - **Three doors, one screen.** The first is a row at the foot of the meal
    editor sheet — *edit for this week* — under the sheet's week strip, which
    shows the batch the meal comes from and so the days a change covers. The
    other two are where a planned recipe is *looked at*: the Week's dish row
    and the Cook card's title open the recipe page **with the week they belong
    to** (`/recipes/:id?week=…`), and that page then prints one band under its
    title — the line-size week strip with the cook days underlined, plus
    "edited for this week" once there is a variant — and gains a second ⋯ item
    beside its own, renamed, "Edit recipe": **"Edit for this week"**. The band
    is the condition of that item, not decoration: it shows which days a tap
    would change. The week is re-checked against the plan
    rather than trusted, so a stale link offers neither. That page also
    **holds the week**: its Ingredients tab draws the week's effective lines
    read-only, in week mode's own grammar — a replaced amount as the week
    states it, an excluded line struck, an added line after the last group,
    an included optional line with its tag lit — and the `optional` tag is
    the one control on it, ticking a line in or out for that week without
    opening the editor. From the Library the page is untouched (Favorite ·
    Show line macros · Edit · Delete), and Cook stays read-only — its title
    carries the week, it does not write it.
    Still not a fourth target on the dish row: a control drawn on every row is
    a target every row pays for.

### Batch cook plan (DERIVED) — the second view
Groups the week's `plan_entry` rows **by recipe** — the ingredient entries are
not cooked and are left out by name, not by accident — then splits each group
into **cook sessions** bounded by shelf life:
- `cook_session (derived): recipe_id · covers[] (plan_entry ids) · cook_day (default = earliest covered day, user-adjustable) · total_portions (Σ demandPortions over covered — a double) · scale_factor (total_portions / recipe.servings_base)`
- **Clustering rule (greedy, not a solver):** sort the days a dish appears; start a session at the first; include each later day within `keeps_for_days`; open a new session when one falls outside. O(n log n).
- **"Same dish too far apart" → two things to cook**, each labelled why ("keeps 4 days"). Replaces manual leftover linking — batching is derived from demand, not hand-assigned.
- **Scaling helpers apply to the session batch (step 7.6):** a fractional `scale_factor` gets a **two-way switch** on the session card ("1¾ portions" / "×1 whole batch", whole batch putting "2¼ portions spare" on the covers line) while it is still to cook. A part batch is said in the portions it makes, never its factor (`batchSize`): `×0.44` is the arithmetic, as on the recipe page's scaler, so the switch, a cooked tile's head (`Cooked Mon 7 portions`) and the wide sheet's tick (`1¾`) say portions, and only whole batches read as a factor (`×2`). The side picked is kept on the session's cooking (born then if need be): with the whole batch, what it makes rounds up to whole batches, the shopping list and the cost buy that, and the spare portions are left over once it is cooked. Ingredient quantities scale linearly; cook times / pan sizes may need human judgment.
- **Freezer (core, built in step 5):** if `recipe.freezable`, distant instances merge into one session (cook once, freeze the far share) instead of splitting.
- **A cooking is remembered** ([plan 0062](../exec-plans/active/0062-leftovers-remembered.md)):
  one pot, born at the first tick on any of its meals or the first pick
  from it, with a fixed id; meals link to it (`plan_entry.cooking`). What it
  made is fixed at the first tick; before that it is the live sum of its
  meals. It is bought, and costed, once, in the week of its earliest meal.
  **No automatic sharing across weeks:** a meal of another week shares a
  cooking only when it is picked from it. Picking *Ragù Sat* for next
  Thursday before Saturday is cooked adds Thursday's portions to what
  Saturday makes, bought once in Saturday's week. Saturday's card then says
  `covers Sat + next Thu breakfast` and, until it is cooked, `freeze 2 by
  Tue for next Thu` (weekdays, never dates); Saturday's sheet says `cook it
  all · freeze 2 for next Thu`. Next week's Cook lists the meal as one line,
  `Beef Ragù · Thu · from the freezer` (or `from the fridge`), with no
  reminder and never `nothing planned yet` for it; if Saturday is never
  ticked, Thursday cooks it (`cook it`) from what was bought.
- **What a cooked batch left over** ([plan 0060](../exec-plans/active/0060-leftovers-fridge-and-freezer.md),
  [plan 0061](../exec-plans/active/0061-leftovers-by-the-ticks.md)):
  **no tick means you didn't eat it.** A batch is cooked on the earliest
  day anybody ticked one of its meals, whatever order the ticks came in. One
  nobody has ticked reads `Cook Fri` at its next meal, and the strip, the
  meal's sheet and the Week follow that day as ticks come in; once all its days are
  over it was never cooked and has no leftover — its ingredients are last
  week's spare food (Shop and the picker's *Leftovers*, below). Made is what
  was planned and bought for. What is left is the portions of its meals
  behind us that nobody ate, less the meals planned from it: a **fridge
  row** on the Leftovers page, good till the cook day plus the recipe's
  fridge life (a week when unknown), never stretched to a later meal. Each
  batch has its own: curry cooked Monday and again Thursday is two rows with
  two dates. **Cook asks nothing.** A cooked batch's card leads with a check,
  `✓ Cooked Fri`; its scale shows only when it isn't `×1`; and, in place of
  its covers line, one line says what is in the box and what it is for — `2 left · till Mon`, `1 left · for
  Sun`, `2 left · freeze by Mon for Wed` — opening Leftovers, where it is put
  right. An older *Binned* or *We ate it* answer was carried over as a
  change that takes its cooking to nothing.

- **A batch made ahead** ([plan 0075](../exec-plans/active/0075-recipes-without-servings.md)): a spice
  mix, a stock or a mincemeat is made on a day with **nobody eating it**:
  `made_batch: id · household_id · recipe_id · batches (> 0) · made_on (a
  date) · gone_at`. It belongs to the home, like the week.
  - **Its week cooks it and buys for it**, whole and once: Cook has it as
    `Make Sun · 1 batch · made ahead, nobody eating it · makes 80 g · till 12
    Mar`, its own sub-recipes are cooked for it, and the week's cost counts
    it in the household's figure (under one person's lens it is nobody's
    share, and it is never a meal).
  - **A recipe that uses it takes it from the jar** when there is one on the
    day it is cooked: nothing more is cooked or bought for that line, and the
    dish's cost leaves it out. Cook says so under the dish, `Garam Masala, 2
    tsp, from the jar you made on 6 Sep. Nothing to cook or buy.` This holds
    for a sub-recipe's own line too, and for a line whose amount could not
    have been worked out.
  - **It is there from its day until somebody taps All gone.** Nobody has to
    say it was made; one made and used on the same day counts as made first. A
    day before *All gone* still reads as it was cooked, and so does a dish
    ticked on that day.
  - **What is left is counted, as a leftover's is**: what was made, less what
    each dish somebody ticked took, whichever week it was in. A dish whose day
    went by unticked took nothing. It is an estimate, always said with
    *about*, and either of us can put it right on Cook
    (`made_batch_change: made_batch_id · batches`, one difference per
    correction, so two phones offline both apply). A dish whose amount cannot
    be worked out is *not counted*, and the row says how many. The count never
    takes a jar off the shelf.
  - **The dishes still to come share what is left out in order**, across the
    jars, oldest in date first. One that finds too little says so under the
    dish, `Garam Masala, 8 g, from the jar you made on 6 Sep. Only about 2 g
    left.`, and Shop notes it, `Chicken Curry · about 6 g short of Garam
    Masala · see Cook`. Neither cooks nor buys the difference: make another
    batch, or tap *All gone* and the dishes cook their own.
  - **Past its date it is still used, and says so** (`It’s past its date.`).
    Of several, the oldest in date is taken, else the oldest.

### Recipe additions for the above
- `keeps_for_days` (fridge shelf life) — **core**; drives clustering + freshness.
- `freezable` (bool) · `freezer_days` (nullable) — core (step 5); merges a freezable dish's distant instances into one session.

### Shopping list (provenance-aware)

Persisted state is a **thin overlay**; the cook side of the list is derived, not
stored ([ADR-0007](../decisions/0007-shopping-list-thin-overlay.md)):

- `shopping_list_entry: id · household_id · ingredient_id (nullable) · free_text (non-ingredients, e.g. "paper towels") · checked · unit · week_start_date (nullable)`  ← one per ingredient the user has *touched* (checked off or topped up), plus one per free-text item — both **per week**; holds the check-off state
- `shopping_list_contribution: id · entry_id · quantity · unit · note`  ← **manual top-ups only.** Cook contributions are never persisted — each device re-derives them live from the synced week + recipes (there is no `cook_session` table, so nothing stable to reference). The migration carries `source_type`/`source_cook_session_id` columns for forward-compat, but `source_type` is always `manual` and the session id stays null in v1.

**Behavior:**
- Generate from the **batch cook plan** → one *derived* contribution per (cook_session, ingredient), quantity = ingredient × session `scale_factor`, computed at read time.
- …**and from the week's own entries**, for the meals that are a bare
  ingredient (migration 0033): quantity = its stated per-portion amount × its
  demand, computed at read time too. A snack belongs to no cook session, so a
  derivation that walked only sessions would leave a hole in a list somebody
  shops from. Its provenance segment says *when* — "Snack · Tue" — because the
  item's own name is already the *what*; it degrades on an unrecognised unit or
  an unusable measure exactly as a cook line does, and sums into the same line
  as any recipe that also uses the ingredient, so it is bought once.
- Display groups by ingredient, sums derived + manual contributions in canonical base (density-converted; measure-quantified lines fold into the mass subtotal via their gram weights), and keeps the breakdown behind each row's chevron: *"Flour — 500g · Curry batch (cook Mon) 300g · Cookies 150g · +50g manual."* **On a phone the breakdown is folded**, so a row is one line or two. A row acts from two places only: its check box ticks it (a 44 × 44 target), and the chevron after its amount opens and folds the breakdown in place (a 48 × 48 target reaching the row's right edge), a single-source one included, with the manual top-up as its own full-size row that opens its edit sheet. The name, the amount, the sub-line and the gaps do nothing on a tap; the basket's rows untick from their box and *At home*'s go back from their house. The chevron after the amount says what is — right while closed, down once open — and a free-text item has none. What is open is this phone's and lasts the visit; ticking a row folds it. From 1024 the breakdown is the pane beside the walk instead.
- **Folded sections.** Under the aisles, the basket, *At home* and the plan's notes (unresolved components, jars with too little left, retired ingredients, lines left out) are one counted line each — `IN THE BASKET · 12`, `AT HOME · 3`, `3 notes from the plan` — with the same chevron pair, opening in place. The notes line is amber with ⚑ while any note is a defect, and muted when every note is a line left out.
- **Shopped in the measure it was asked for:** when *every* contribution to a line was quantified in the same measure, the line's total is a count of that measure — "1 can (400 g), drained" — with the mass it weighs beside it as the secondary. You buy cans, not 8.47 oz. The moment a plain mass/volume line or a second measure joins the sum there is no single countable answer, so the canonical family sum prints as it always did; each provenance line keeps its own words either way. The ingredient's default unit biases only a sum that real mass/volume lines stated — never a measure-only one, which stays in the basis the measure folded into.
- **Whole-unit hint (step 7.6):** a fractional single total that is *not* already counted in a measure is bought whole: a plain count of 2¼ reads `3 piece`, and a mass total read through the ingredient's primary measure reads `3 potato, large` over `need ≈ 2¼ · 600 g`. The weight is still on the row, never replaced (invariant 3).
- **A row that rounds leads with what you buy** ([ADR-0016](../decisions/0016-a-measure-that-weighs-a-piece-is-its-word.md) point 4): a fractional measure or piece count prints the whole count bought, `3 lime, whole`, and its sub-line opens with the need, `need 2½ · 167.5 g`. The `≈` of a count read from a weight stays on the need, because what you buy is a whole number. A row that does not round prints its total as summed. The sub-line reads at home, need, weight, price, each only when it applies, and beside an amount at home the need is what is left: `1 at home · need 2½ more`; the at-home pass keeps the need, unrounded, on its amount chip.
- **A line at a retired ingredient buys nothing, and is named rather than
  dropped.** A row the household retired is not a fact about food any more —
  its name, aisle and density are all stale — so neither derivation shops from
  it: the recipe line and the bare-ingredient meal both leave the aisles. They
  are not silent about it either. The list's **third echo channel** names each
  one under the row's last known name, in the unresolved echo's amber voice:
  *"Sauerkraut · ingredient removed · pick again in the recipe"*, or *"Skyr ·
  food removed · pick again in the plan"* for a planned meal, because that is
  where its pick is. The planned
  meal's row is kept deliberately — it used to vanish with its check-off,
  which is how a missing snack went unnoticed. The words are the recipe page's
  and the editor's, one vocabulary for one kind of broken line (see
  *Ingredient*: a retire is refused while a live line names the row).
- **Top up** = persist a `manual` contribution against the entry (find-or-create).
- **Adding starts from one field at the top** ([plan 0056](../exec-plans/active/0056-shop-refresh.md) R4, R9): `Add to the list`, under the `To buy · At home?` toggle, and not drawn while `At home?` is on. Typing puts the picker's own answer where the walk was — spelled-right rows, else the *did you mean* band — until the field is cleared or left; a result already on this week's list says so, `Produce · on the list · 3 lime, whole`, because a pick tops it up. Every search with text ends with the same two rows: `＋ "paper towels" as a non-food item`, which adds the words with no second sheet, and `＋ "paper towels" as a new food`, which opens the food form and lands its row on the quantity sheet. Picking an ingredient opens the shared quantity sheet on its usual amount; **Add to list** writes the top-up and the field clears, and backing out adds nothing.
- **Check-off** = on the entry (rolled-up ingredient), not per contribution.
- **Already at home** (migration 0058, [plan 0055](../exec-plans/active/0055-already-got-it.md)):
  before a trip, either of us says what is already in the cupboard, through
  an at-home pass entered from the `To buy · At home?` toggle under the sync
  line, and left by tapping back to `To buy` (or leaving the tab) — no swipe,
  no long-press. In the pass the tick is a house: a tap on the row says all of
  it, a tap on its amount opens a sheet (the wide pane, from 1024) asking how
  much. The amount is stored **as said** on the week's entry
  (`at_home_quantity · at_home_unit · at_home_measure_id`) and is always an
  amount, never "all": a tap stores the need as it stood, so a week that
  grows brings the row back for the difference. It is taken off the summed
  need honestly — through the ratio table, a density, a measure's weight or
  the piece weight, or not at all, when the row reads
  `200 g at home · not counted (no density)`. Imprecise words (`to taste`)
  ride along with the measurable total. A row with two measurable totals
  (only after a density or piece weight was deleted) cannot take an amount
  and says why. A **part-have** shortens the row, and its sub-line opens with
  `200 g at home`; the provenance still says the need. A **whole-have**
  leaves the aisles for an **At home** section under the basket — muted,
  never struck through, no price — and a tap puts it back. The trip's
  estimate drops by what is at home and says nothing about it; the Week's
  cost, receipts and the tick are untouched, and a row moving to *At home*
  never plays the last tick. With nothing open and nothing ticked the list
  closes on *everything's at home*.
- **Last week's spare food, offered as at home** ([plan 0059](../exec-plans/active/0059-use-it-up.md)):
  a row whose ingredient has spare fresh food from the week before (*Use
  up*, below) carries `300 g left from last week?` — or `½ onion, medium
  left from last week?`, in whatever words the row says its own amount —
  with **Use it**, which writes the at-home amount above: the spare, never
  more than the row still buys, a count coming down to the quarter below
  rather than up past what is spare. One **Use all** above the
  aisles (`2 things left from last week's shop`) says every offer at once.
  Nothing is taken without a tap: a guest or a forgotten tick would leave
  the household short.
- **Priced at the cheapest seen** ([ADR-0017](../decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md)
  rule 1): an open row prints its figure plain and to the cent with where the
  price was seen, `550 g · $1.80 at Aldi`, because the cheapest seen may send
  you to another store. A row with no receipt in the last 90 days reads the
  latest price and says its month (`$2.42 at TJ's, Jun`, `$2.42 at Aldi,
  Sep` or `$2.42 · base price, Sep` off a base price). A row that rounds up
  is priced on the whole count bought (three limes, not two and a half), a
  part-have on what is left. The sync line sums the same figures, `≈ $51 at
  the cheapest`, or `at least $51 at the cheapest · 1 row unpriced`, and
  keeps those words when some rows fell back.
- **Scoped to a week** (migrations 0019 and 0036): every entry carries the first day of the week it was made against, so a tick made while looking at next week belongs to next week's list. That includes a *free-text non-food item* — you wrote "paper towels" while shopping for one week, and it is bought on that trip, so it does not follow you onto every future list. A contribution rides its entry and stores no week of its own. `week_start_date` stays nullable for the rows older clients wrote; a week-less free-text row is backfilled onto the start of the week its `created_at` falls in. There is still **no unique index** on an entry (0006's reasoning is unchanged: two offline devices must each be able to create one and converge later); convergence simply happens within a week.
- **Storage rule:** only what cannot be re-derived is stored (check-off, manual top-ups, free-text items, the amount at home) → nothing to reconcile between devices when the week or a recipe changes. An ingredient entry is displayed only while it has at least one live contribution (derived or manual); when its last one vanishes it drops off the list, its checked row staying inert. (`supabase/migrations/0006_shopping.sql`.)
- Batching is resolved in the cook plan, so each dish is bought once at its batch size (no double-buying, no manual leftover bookkeeping).

### Price & receipt (what a shop cost)

One ledger of what was paid, a base price on each row, and every money figure
in the app derived from them at read time
([ADR-0017](../decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md)):

- `receipt: id · household_id · store · purchased_at · subtotal_cents ·
  tax_cents · total_cents · source` ← one shop.
  `store` is a word, not a row (no store table): whatever the household calls
  it, offered back as a chip next time. The printed figures are kept as
  printed and never re-derived. `source` is `photo`; `manual` is what a build
  that predates base prices wrote for a hand-typed price, and still reads as an
  ordinary receipt.
- `receipt_line: id · receipt_id · printed_text · name_printed · cents ·
  count · discount_cents · kind · ingredient_id · pack_basis_amount ·
  pack_amount · pack_unit · measure_id` ← one row of the strip, and the app's
  **price fact**
  when it is an `item` naming an ingredient and stating a pack. `kind` is
  `item` · `not_food` · `tax` · `fee`, and only an item line may carry an
  ingredient or a pack (a constraint, not a convention). `name_printed` is the
  printed words with the money taken off — what a card is titled with, and
  what the match memory is keyed by.
- `ingredient.base_price_cents · base_price_pack_basis_amount ·
  base_price_pack_amount · base_price_pack_unit · base_price_measure_id ·
  base_price_set_at · base_price_store` ← the row's **base price**: what the
  household usually pays for a pack, and optionally at which store (a word
  from the same chips a receipt's store is picked from), typed on the ingredient page and on no receipt, so it never
  reaches the ledger or a week's *spent*. The pack is kept in the same two
  denominations a line keeps it in. Whole or absent (a constraint).
- **Which price a cost reads** is one of two rules. Every cost but the
  Shop's reads `costPriceOf`: the newest price paid on a live receipt, else
  the base price, else unpriced. A base price set after a receipt does not
  outrank it. The Shop (its rows, its trip, and Ask's answer about the trip)
  reads `shopPriceOf`: the cheapest per-100 figure paid on a receipt dated in
  the 90 days up to today, in the row's basis and after the printed discount,
  a tie going to the newest; with nothing paid in that window, exactly what
  `costPriceOf` reads.

**What is load-bearing:**
- **The pack is kept twice.** `pack_basis_amount` is what the cents bought in
  the row's basis unit and is the only number a figure is derived from;
  `pack_amount` + `pack_unit` (a catalog unit id) is what the person *said*,
  and where they tapped one of the row's own measures instead, `pack_unit` is
  null, `pack_amount` is the count of it and `measure_id` carries the word.
  The two must be able to disagree: a household that re-weighs its `bag` is
  saying what a bag is today, and last month's $3.49 bought last month's bag.
- **The count is not part of the pack.** A how-many sub-row under an item
  (`8 @ $2.99`) attaches to the line as `count` (≥ 1, only ever more than one
  on an item line). `cents` already includes them all; the price divides by
  `count × pack_basis_amount`. The pack is what ONE comes in and carries to the
  next receipt; the count arrives fresh from the paper
  ([import-and-matching.md §12.3a](./import-and-matching.md#123a-the-count-sub-row)).
- **`ingredient_id` is the household's answer, not the vocabulary's.** It is
  set in review, and the same column is what a later receipt's match memory
  reads back — a `SELECT` over this household's own lines, per
  `name_printed`, most recent answer winning. No alias is ever written from a
  receipt.
- **Printed figures are the paper's and never move.** Editing a kept receipt
  rewrites its lines; `printed_text`, the printed totals and the date stay as
  read. A price paid is corrected on its receipt, never on the ingredient
  page; taking a base price back clears it whole and leaves every receipt as
  it was.
- `purchased_at` is stored as **wall time**: the paper's own clock components
  with a `Z`, never converted, so a Sunday evening shop cannot file into
  Monday's week on a phone seven hours west.

---

## 5. Feature specs

**Navigation (design board "Navigation · v2", shipped):** four tabs — **Library ·
Week · Cook · Shop** — are the loop, under **one** bottom bar that never moves.
The tabs are branches of a single shell, so a switch is a 120 ms opacity-only
cross-fade of the content with the bar held still, and each tab keeps its own
scroll and its own view state (the Week's per-person lens survives a trip
through Cook). Everything else — a recipe, the editor, import, the ingredients
manager — is **pushed over** the shell and covers the bar, keeping each
platform's native push and back gesture. Back on a non-Library tab returns to
the Library and a second back leaves the app. Sheets and dialogs open above the
whole shell. The mechanics, the full back table and the rules that are
structurally enforced: [`../design-docs/navigation.md`](../design-docs/navigation.md).

**Errors & sync health (shipped):** one rule — *a toast reports an act, a banner
reports a state*. Every write reached from a widget goes through one guarded
door, so an action that didn't happen says so in the user's own noun and offers
Retry; a screen that couldn't load says what, why and Try again. Sync health is
one provider read by three quiet surfaces — the shell's banner, a line on the
`/account` screen under the household roster, and, because Shop is the one
screen two phones drive simultaneously, in a supermarket, walking apart, a
line under the shopping list's header in that screen's own noun (*2 ticks
waiting*). Being **offline is never reported**: the app
distinguishes *waiting* (the offline-first design working, always muted) from
*stalled past five minutes* and from a write the server **refused and
discarded**, which is the only place data is lost and now the only red one. The
words, the thresholds and the seven things the app deliberately stays quiet
about: [`../design-docs/errors-and-sync-health.md`](../design-docs/errors-and-sync-health.md).

**Import (webpage or photo):** paste a URL or a set of photos and get one
reviewable recipe. How the page or the photos become lines, how a line is
matched to the vocabulary, and what the review commits:
[`import-and-matching.md`](./import-and-matching.md).

**The review screen** is one always-editable list — the match decides only how
a line starts, never whether it can be changed:
- **A line that named a number and no thing is validated as `piece`**
  ([ADR-0015](../decisions/0015-piece-weight-is-a-row-fact.md)). "2 red peppers"
  is a `piece` line, and it is clean exactly when the matched row admits
  `piece` — a `piece` default with a stated piece weight. On a row that does
  not, it is the **ordinary `unitNotAllowed` gate**: amber, "Pick a supported
  unit", the row's measures and units as did-you-mean chips, Save held. There
  is no `inferred` mark, no counts-as line and no revert, because nothing was
  guessed.
  - **The review never enters a piece weight.** It is the ingredient's
    property, not the line's, so the fix is the row's own form — the
    chosen-ingredient row on the card opens it — or picking another unit or
    measure chip. A weight typed there admits `piece` for that row and every
    other bare count of it, everywhere.
  - **A line that NAMES a thing is never overruled.** "1 **bunch** cilantro"
    keeps its flag: a bunch is about twenty-five of cilantro's 2.22 g sprigs,
    and no row fact answers a word the vocabulary does not carry. A refused
    `cup` is a *density* gap and a refused count is a *piece weight* gap; each
    names the number it wants.
- **The header is the editor's** (plan 0025 #4, board frames a/b): TITLE ·
  SERVES · MAKES (both denominations) · MEASURES · TIMES · SHELF LIFE ·
  FILE UNDER are the recipe editor's own `RecipeHeaderForm`, rendered over a
  header draft
  the review holds from the moment the page arrives. Prefilled only where the
  page plainly said it — servings, a plain-amount yield, the printed cook and
  total times — and unset otherwise (shelf life, a section); filed into the
  default book from the start so FILE UNDER shows where it will land. What
  only the review knows is drawn *around* the form, never inside a copy of
  it: the never-invent strip above, *from source: …* under MAKES. A page that
  prints no serving count leaves SERVES empty. Nothing in the header gates Save; every
  column of it rides the commit.
- **The METHOD is editable here**, with the same step cards as the recipe
  editor (seam D4) — the screen most likely to need a method fix used to be
  the only one that could not make it. Chips key on the preview's line ids
  and convert back to line indexes at commit; a chip whose lines were all
  dropped demotes to plain prose. The one thing the review cannot do is mint
  a brand-new line, and the picker's add-a-line door says so.

**MEASURES is the recipe's own words, under the MAKES they depend on**
([ADR-0018](../decisions/0018-a-recipe-measure-is-a-named-amount.md)). A word
is what the household calls one of what this recipe makes, stated exactly as an
ingredient's word is — a label and an **amount in a unit**, *a blob is 15 g* —
so another recipe's component line can say `3 blob` of it and the aioli's own
`makes 300 g` turns that into 0.15 of a batch. Nothing in the app knows what any
word says.

- **It can only be set once MAKES is.** With no yield stated the list is drawn
  with one sentence and no controls — *"Say what a batch makes first, under
  MAKES. A word like “blob” is a size, and a size is only a share of a batch
  once the batch has one too."* — because a form there could only refuse. The
  unit chip offers the families MAKES states and nothing else; a recipe has no
  density, so the way to say a blob in millilitres is the second MAKES
  denomination.
- **The row is the door to re-stating it**, and the row keeps its id, so `blob`
  moving from 15 g to 18 g follows through to every line already saying it. The
  bin is refused while anything still says the word — *Can’t delete “blob” yet ·
  3 lines still say it, in 2 recipes* — with **Show me where** listing them.
- **Editing MAKES re-evaluates the list as you type**, and a Save that takes
  away the family a live word stands on **asks first**: *"“blob” (15 g) has
  nothing left to be a share of after this."* It warns, never refuses — what a
  batch makes is the recipe's own fact — and nothing is deleted; the lines
  saying it read as unresolved until MAKES says that family again.
- **It defers, like every other header fact** ([ADR-0011](../decisions/0011-one-save-one-write.md)):
  a word typed here rides the draft and lands with the recipe's own Save. The
  **import review hosts the same list** and prefills nothing into it — an
  extractor prints units, and a household's word for a blob of their own sauce
  is in no source page — and a word typed there rides the commit.
- **The other door is the `＋` on a component's quantity dock**, and it is where
  a word is usually coined: the household thinks of `blob` while writing the
  recipe that *says* it, not while editing the sauce. It swaps that sheet's body
  for this same list, aimed at the **target** recipe, and it has no Save — every
  tap is a write, the word is live at once, and back returns to the amount with
  it already picked, so the line reads `3 blob`. The dock watches the target's
  words, so nothing has to be reloaded for the chip to be there; a word retired
  there that the line was counting hands the selection back to the yield's own
  unit with a note. The list is the same widget either way: what changes is
  whether the host has a Save.

**The recipe editor's ingredient line is that same card.** At rest it is the
row the recipe page prints — `[amount] [name] [note]`, bare on its hairline,
with the grip beside it — and **anywhere on it opens the card in place**: the
identity behind `change ›` in the head, the `optional` toggle on the flag row,
the amount as a chip that opens the quantity sheet, and the **notes field**,
which is the door a note never had (the column has always been there; only the
import review could write it). The bin moves into the head beside the chevron
that closes the card, *used in N steps* moves onto the card under the head —
where it stands over the two controls that can break a method chip — and
starting a drag closes every open card. Several lines can stand open at once,
each surviving a keystroke in another. What the editor pays for it: changing an
amount is two taps, row then chip. What it buys: one gesture instead of two
invisible doors on one row, and a note a cook can set where the line lives.

**The vocabulary is grouped by section (shipped):** `/ingredients` lists the
whole vocabulary under **aisle headers**, in the same shop-walk order the Shop
tab groups by (`core/aisles.dart` — one order, shared, because somebody who
learned it on one screen should not meet a different one two taps away), A–Z
within a section. **Other** follows the eight named aisles — it is where you
look once they have run out — and the categories a household coined come
after it, alphabetically. A header
says the section, so the row's fact line no longer repeats it. **Search still
replaces the whole list** with one flat run of results — and those rows keep
their category, because nothing else there says where they live.

**Fleshing out a stub (step 8.5, shipped):** a stub needs density/macros before
it counts toward conversions or macro totals. It surfaces as a **band pinned on
top of the whole vocabulary** in the Foods manager (`/ingredients`), above
the aisle sections and not as a separate queue screen — a vocabulary you can
only see when it is broken is not a vocabulary you can edit. **Nothing prefills a stub.** A row is matched to the
USDA reference set only when a person opens the form's `Fill it in from ▸ Look
up in USDA`, searches it and picks a food; the pick fills the *draft* — the
description, the density and the macros — and one Save writes the row with
everything else on the form ([ADR-0011](../decisions/0011-one-save-one-write.md)).
A barcode scan fills the draft the same way from Open Food Facts, and
`Fill it in from ▸ Read a label` fills it from a photograph — or a screenshot —
of the pack's own nutrition panel, read by the `read-label` edge function,
which returns only the figures the panel printed, so one it does not state
stays empty rather than becoming a number nobody could find again; a serving
line that weighs a volume (`1/3 cup (40g)`) also fills the density, onto a
form holding none. The form is covered by the import's reading screen until the
figures land. The phone
never reads the reference set directly (ADR-0005): the search is a read-only
server function. Filling in is never promotion: **macros gate `complete`, density does not, and
confirming is an explicit human act** in the flesh-out form (reversible —
a `complete` row can be un-confirmed).

**The ingredient page reads before it edits (design board "Food detail",
shipped):** `/ingredients/:id` is **one route in two postures**. A row that
exists opens as a **fact sheet** — the same four groups (Identity, Nutrition,
Units & measures, Price) with each field's value *stated* rather than offered,
the status strip, and nothing to commit — and `⋯ ▸ Edit` turns the same page into
the flesh-out form, which Save, Mark complete and back all put back down onto
the fact sheet. Every stated line is a stored fact restated in the words the
field itself uses (the picker row's macro line, the density and piece-weight
entries' own sentences, the admission chips' labels): the two postures share
one set of sentences so they cannot tell two stories about one row, and the
reading posture adds no fact the form does not already hold. Honest numbers
hold here too — a row with no panel reads **needs macros**, never four zeros.

**Price is one group with two hosts.** The fact sheet and the form draw the
same widget, last: what the row cost latest and what was paid before it — each
a tap onto the receipt that carries it — and the row's **base price** as its
own entry (`BASE`), a tap onto the price sheet, or a `set a base price` door
while it has none. The hint beside `BASE` says which one a recipe reads. It is
the **one section the form's dock does not hold**: the price sheet writes the
base price when Done is tapped, the form carries a line saying so, and
backing out of the form does not take it back. `/ingredients/new` has no row to
hang a price on, so the group says that and offers no door; a price is never a
condition of the first Save.

**`On receipts` shows what the receipt door remembers.** The importer recalls
this household's own past answers per printed name
([`import-and-matching.md`](./import-and-matching.md) §12.4.1), latest answer
winning — and a memory nobody can see is a memory nobody can check: a store that
mis-transcribes one shop's line files a second answer under a second key and both
go on being recalled. So the fact sheet ends with a **folded** section listing
every distinct name this row has been matched to on the household's receipts,
newest first — the name as printed, how many lines carry it, the shop that
printed it last, and the date it was last on paper. **A name is a tap onto that
newest receipt**, because the saved receipt is the editable review and
re-matching it there is how the memory is corrected. Shut, it says only `3 names
· 5 lines`; on a row no receipt has carried it is **absent entirely**, because
Price one group up already says that row has never been bought.

It is **not the alias list**, and the heading avoids the word on purpose. The
words at the head of the page are the household's own language and every picker,
search and recipe import sees them; a printed name is one store's abbreviation
that never reaches the matcher (§12.4 — no alias is learned from a receipt). The
two would be confused precisely because they share a page, so one muted line
says which this is and where a wrong one is answered. Unlike Price it is on the
fact sheet alone: reading receipts is not editing the row, and the tap leaves the
page.

An incomplete row keeps **one** call to action on the fact sheet, `Fill it in`,
which opens the form. `/ingredients/new` is always the form (there is nothing
yet to read) and it is the one exit that still leaves the page, popping with
the row it made for the picker that pushed it. **It also has one button.** A
row that does not exist yet is saved `complete` or not at all: `Save` and
`Mark complete` are the same act there, so the dock draws only `Save`, live
only once the row would pass the very gate `Mark complete` applies to a stored
stub, with the standing refusal printed above it in the words the form already
uses. Stubs are what the *seed* leaves for a person to finish and are meant to
run out; this form does not mint new ones. The consequence is deliberate: the
import review's create-new door and the picker's create footer both push this
form, so neither can resolve a line onto a bare stub any more — the person
fills the row in, and the line resolves onto something that counts. `?edit=1` opens the form
directly, and the doors that exist to *change* a field hand it over: a recipe
page's macro-panel fix marker, the import review's piece-weight door, and the
manager's "needs fleshing out" band. The plain doors — a manager row, an
ingredient's name on a recipe line — read.

**The Library (design board "Library · v3", shipped):** the app's home screen —
books, their user-named sections, and the recipes filed under each.

- **Every search field clears in one tap.** An ✕ stands at its end while it
  holds text, here and in Foods, the pickers, the Shop and *Add a leftover*
  (`AnsiSearchField`).
- **The header is a search field and one link.** No screen name: the lit tab
  says where you are, the rule Week, Cook and Shop already follow. The pinned
  field takes the title slot, and the only control beside it is the household
  glyph, which **navigates** to `/account`. That it is a link and not a menu is
  the point — a popover accumulates because adding a row to one is free (v2's
  `⋯` took Household and sync health within a day of shipping), while a control
  that navigates has nowhere to put a sixth item.
- **Creation lives on the shelf it fills.** Every section label carries a `＋`
  opening the two doors that make a recipe (New recipe · Import a recipe) —
  v2's promise word for word, on a row that knows its book *and* its section,
  so `/recipes/new?book=…&section=…` files the recipe where you tapped instead
  of in whichever book `ensureDefaultBook()` returns. The synthetic
  `Unsectioned` label carries one too: that is the door for "this book, no
  section". An expanded card carries **no dashed rows at all** — New section is
  the book `⋯`'s item, which it always was.
- **The vocabulary is a shelf, not a menu item.** A Foods shelf closes
  the library with the book anatomy exactly — a name, a count line
  (`323 foods` on a household fresh off the seed, which carries no
  stubs; a `· N stubs` half joins the line the moment one exists), one
  control — and a `›` rather than a fold,
  because 300 rows do not belong inside a card. It is not reference data filed
  under a menu: `shopping_list_entry` has carried `ingredient_id` beside
  `free_text` since `0006`, under a check that exactly one is set, so a top-up
  is already an ingredient put on a list with no recipe near it. The stub
  badge's old dot retires — a count line says outright what the dot hinted at.
- **`/account` holds the household's homes, what every home shares, this
  phone, and a foot** — each home a card, the one you live in open with its
  week, its money and its kitchen (a page of its own, `/account/kitchen`, an
  oven card each); *Add a home* and *Invite someone* as chips under the
  cards, *Start* and *Join* in the `⋯`. *Every home* holds the key's status
  (opening Account → *Claude*) and each member's usual portion as a `−/+` row
  that also takes a typed amount. *This phone* is Health Connect, on Android
  only. The foot is *Replay the welcome tour* and Sign out with its confirm,
  then the quiet sync line, which becomes the foot's first row when it is
  wrong. A pushed page, not a fifth tab: the four tabs are a loop (find ·
  plan · cook · buy), and this is visited monthly. The *loud* half of sync
  health does not live here — a stall or a refused write still raises the
  shell's banner over whatever you are doing.
- **Health Connect, on Android only (plan 0054, phase 4).** One switch under
  Account's *This phone*, *Send my meals to Health Connect*, per phone; turning it on asks
  Health Connect's permission (write nutrition, nothing read) and stays off if
  refused. While on, each tick, untick, swap or `−` reaches Health Connect a
  moment later: the member's own meals over this week and last, one record per
  meal at their share, replaced rather than duplicated (`features/health`,
  `MainActivity.kt`). A meal whose macros do not resolve is not sent and is
  named under the switch (`Office lunch has no macros`). A pass that does not
  get through says so there too (`Not sent · Try again ›`), and is tried
  again whenever the app comes back to the front. While off, one row —
  *Manage in Health Connect ›* — opens Health Connect's page for Ansi;
  switching off deletes nothing, as the platform does. A phone without Health
  Connect says so, and iOS and the web draw nothing.
- **Search is a field pinned under the header**, not a sheet or a route. A live
  query REPLACES the tree with flat rows carrying a `Book · Section` filing
  line (without it, two recipes called "Ragù" in two books are the same row
  twice); clearing it restores the tree exactly, folds included. Titles only in
  v1 — an ingredient-level search ("recipes with almonds") is a different query
  shape and needs a row that explains its own hit. Matching is the shared
  deterministic predicate (ADR-0004), never a second matcher.
- **Books fold** from a chevron on the header, default open, remembered per
  device. A folded book keeps its honest count line (`42 recipes · 3
  sections`), because a fold that hides how much it hides is a fold you stop
  trusting. Sections do not fold.
- **A book's `⋯`** offers Rename · New section · Move up / Move down · Delete
  book. **Delete is refused when the book holds recipes**, naming the count read
  at the moment of the tap, and the refusal is a door: "Move them to…" re-files
  every recipe into another book **unsectioned** (a section belongs to the book
  it was named in) and says so before it acts. Deleting the household's only
  book is refused separately — `ensureDefaultBook()` would re-mint one, and a
  book that reappears is worse than a refusal.
- **A recipe row is title · ★ (only when favourited) · serves N · › · `⋯`.**
  One that says no servings reads `makes 80 g` in that place.
  The star still only **reports** — it is drawn on the row and toggled from the
  row's menu, never by touching the row, so the row's own tap still means
  exactly one thing: open the recipe. The menu is *Move to…* and the favourite
  toggle. **Move to…** re-files one recipe where the shelves are visible rather
  than through the editor: every shelf in every book, the one it is on marked
  `here now` and unpickable, and the sentence said before it acts — the delete
  refusal's "Move them to…" grammar in the singular. It writes through a narrow
  `setFiling`, never a whole-recipe save: moving a recipe is not an edit of
  every field it holds. No shelf-life chip and no macro
  badge: shelf life is a planning fact, and on honest numbers a macro badge is
  a number nobody asked for or an `incomplete` nag on most rows.
- **Empty states are honest.** A count of zero reads "no recipes yet", never
  `0 recipes`. An empty shelf offers the two doors in place — it has no section
  labels to hang a `＋` from, so the dashed pair stays exactly where it has
  always been. A search with no
  hits echoes the query as typed, over `＋ new recipe called "…"`, which carries the query into the
  editor as the title (`/recipes/new?title=`), and `⤓ import a recipe instead`.

**The recipe header's FILE UNDER** is one line, not a question: `BOOK · SECTION`
in the recipe page's own eyebrow words, with `change ›` opening the shipped book
+ section picker. A recipe made from a section's `＋` opens already filed there,
so the form states a fact. The control stays because the same form renders for
every existing recipe, and because two creation doors have no shelf to inherit —
the Week picker's `＋ new recipe` and the no-hits state — where a wrong default
is now visible and one tap from right.

**Pickers (step 7.7 — design board "Pickers v2", shipped):** one selection
anatomy, two contents. Both pickers share a sheet shell (top-anchored search,
source-tab slot, footer slot):

- **Ingredient picker** (recipe editor + shopping top-up): a Recent section
  (recently used in lines/top-ups) before any query; dense information-honest
  rows — category, capability hints ("has density", "3 measures"), a per-100
  macro line for complete rows, a `stub` badge (never zeros); an add-new
  affordance that carries the typed query into `/ingredients/new`, where the
  row is filled in and saved `complete` before the picker resolves onto it. Search is the
  shared three-tier rule (exact · every-token word prefix · a guarded
  typo tier that runs only when the first two find nothing, rendered under a
  `DID YOU MEAN` header) — see
  [`search-and-matching.md`](../design-docs/search-and-matching.md). Still
  deterministic and still ADR-0004: no index, no model, and nothing resolved
  without a human picking it.
- **Quantity + unit chips** (replaces every unit dropdown): tapping a
  quantity opens a sheet — ingredient card (name + macro line), quantity
  input, a live honest conversion line ("≈ 610 g · via density
  1.02 g/ml" — shown only when the unit system can actually bridge), then
  the chip row (**the row's own measures first**, with their provenance
  dots and in the order the household dragged them · the default unit and
  the rest of its family · the demoted other family · imprecise after a
  divider · a `+` chip) riding the keyboard at the
  sheet's bottom — the stack above the keyboard reads chips → Done →
  keyboard (Done sits between the chips and the keyboard; no native
  accessory view). The default unit is fronted **whatever its family**: a row
  whose default IS an imprecise word leads with that word, once and ahead of
  the divider, so a spice said in pinches does not open on grams.
  The `+` chip opens the manage-measures state (list +
  add form, see above). **A surface with nothing stored opens on the first
  chip** (`firstOfferedChoice`) — the row's whole measure where one weighs a
  piece, else its first word, else the default unit, which is where the row's
  own words run out; one that has something to reopen on (a line being
  edited, a pack in the words it was last bought in) opens on that instead.
  The stored selection is always offered: an
  off-filter value (a merge-hidden duplicate measure, a no-longer-allowed
  unit, the row's serving) stays reachable, subtly marked "not in filter";
  deleting the selected measure in the manage state resets the choice to the
  default unit with a visible note (never a silently tombstoned reference).
- **The same chip row on a sub-recipe component line**, because it is the same
  question asked about a recipe rather than a row. It is **one widget**, handed
  whichever offer the surface's own rule builds; a component's offer is the
  target recipe's **own words** first (`3 blob` of a sauce — ADR-0018), the
  whole-batch word ahead of them, then `batch`, then the kitchen sizes of each
  family the recipe's `makes` states. A word is an amount, so it resolves
  through that same `makes` and the conversion line still lands in batches —
  *"3 blob = 0.15 of a batch · a blob is 15 g"*. Exactly one denomination
  leaves the sheet: picking a word clears the unit and picking a unit clears
  the word, because the line's number counts one thing. Every door onto a
  component line opens this sheet, the week variant editor's amount cell
  included. A word the recipe can no longer hold is offered only where a line
  already says it, marked; a word that has been **retired** lights no chip at
  all — the number is kept, the line reads *"3 · its measure is gone"*, and the
  pointer stays until somebody picks a chip or the word comes back. Cook's
  component card quotes such a demand in the words it was written in, showing
  its work: *"3 blob → 45 g → 0.15 of a batch"*.
- **Leftovers** ([plan 0059](../exec-plans/active/0059-use-it-up.md),
  [plan 0060](../exec-plans/active/0060-leftovers-fridge-and-freezer.md),
  [plan 0061](../exec-plans/active/0061-leftovers-by-the-ticks.md)):
  with nothing typed, the planning picker leads with what is already cooked,
  judged on the day of the meal being planned. **Fridge** then **❄
  Freezer**, each soonest to go off first; an empty one has no subhead. A
  fridge row good that day reads `1¾ left · till Wed` beside its `leftover`
  tag; a freezer row `2 left · till Jan`. A fridge row that will be past its
  date by then, of a dish that freezes and would still be in date frozen, is
  offered under Freezer as `2 left ·` and a blue `❄ freeze by Mon` tag;
  picking it assumes the freeze is done. A row past its date today, a row
  with nothing left and a row in the household's own words are never
  offered. **A pot not cooked yet** is offered too, by when it cooks:
  `Beef Ragù · cooks Sat`, with the blue `❄ freeze by Tue` tag when the day
  reaches it only from the freezer. That is a cooking nobody has ticked
  yet, or meals of an earlier week that no cooking holds yet (a meal of
  the same week already shares its batch when it fits, so that week's are
  not offered). A pick opens the confirm sheet on a leftover card: *Not
  cooked again, not bought*, whose portions say what the meal leaves (`¾
  still left after this`, `uses all of it`) and will not plan more than is
  left; or, for a pot not cooked yet, `cooks Sat` and *Cooked with it,
  bought once*, which adds the meal's portions to what it makes. The meal
  links to the cooking (`plan_entry.cooking`), born on the spot when it
  has to be. Then the
  recipes that **use last week's shop**: spare food is last week's fresh
  food (produce, dairy, proteins) left once its cooked meals are counted —
  what was in the house (at home, plus what the receipt's packs bought,
  else the shop's whole count or the pack its price states) less what was
  used, a batch whose days passed unticked counting as never cooked — all
  weighed in the row's basis unit, a row that will not weigh left out. A
  recipe — its own lines and its sub-recipes' shares of theirs, optional
  lines left out as the shop leaves them — scores by what the amounts it
  would use cost at the row's unit price (ADR-0017), for the household's
  usual meal and never past what is spare — so a bulk jar adds what a spoonful costs and half an onion next
  to nothing; up to three are offered, each scoring at least half the best,
  naming what each uses as chips (`300 g baby spinach · ½ yellow onion` —
  a count where the row states a piece weight). *what's left ›* opens the
  one pane that shows the food, how it was worked out (`500 g in · 200 g
  used`) and where the cut falls. *Had instead* is
  offered neither.
- **Recipe picker** (planning): Recent · Books · Favorites tabs; day-tagged
  "already this week" quick picks, one per dish naming every day it is
  planned (`Fri + Sat`); rows carry filing, last-planned recency,
  shelf-life chips, and per-serving macros or the `incomplete` badge with
  its reason; an "Eating: Ada & Jun · shared" footer. Title search is the same
  three-tier rule the ingredient picker uses — as is the editor's "Your
  recipes" section, pinned by a cross-picker test. It searches **recipes and
  foods together**: under a typed query a FOODS section follows
  the recipe rows, carrying its own `DID YOU MEAN` band, so a meal that is a
  bare food is planned through the same door and a cook never has to know
  before searching which of the two the thing they want is. With an empty query
  there is no such section — nobody opened *add a meal* to browse the
  vocabulary. *Recent* offers a dish that says no servings when a week is being
  planned, since it can be made ahead; as a feast's dish or a *Had instead* it
  is left out until something is typed.
- **Confirm & place:** picked card with the honest macro line, **Serves** when
  the dish says none (what is said is written on the recipe with the meal;
  left unsaid, *Add* still works and Cook shows the gap), a **slot**
  picker (the four defaults plus a `+` that names a custom one, opened on the
  day's next unfilled default — Breakfast on an empty day), and, when the
  dish already cooks that week, the week strip of the batch it joins (the cook
  day solid, the fridge days tinted, the new meal outlined, a freezer day when
  it is reached frozen) captioned "from Monday’s batch". The **day is not asked**: every add starts from a day card, so the
  day arrived with the flow and the sheet states it — as the subtitle ("to ·
  Wednesday") and on the button ("Add to Wednesday"). A wrong day is one
  back-tap while the sheet is open, and remove-and-re-add once it is placed.
  A dish with a **pot to eat from** asks once, above the slot: **From
  leftovers · Cook fresh**, neither picked; *Add* waits for one. A pot is
  what the picker's *Leftovers* would offer for that day: a fridge or
  freezer row with something free (`2 left`), or a pot not cooked yet
  (`cooks Sat`), the soonest to go off first. It asks wherever the dish was
  found: Recent, Books, Favorites, a search or a quick pick. From leftovers
  links the meal to the cooking: not cooked, bought or costed again, no
  batch strip, and capped at what is left; from a pot not cooked yet it adds
  its portions to what that cooking makes. So adding a dish again from the
  recipe list after cooking is a choice, never a silent new cook. Stepping
  the portions back to the eaters' own total clears the override.

- **Make a batch** ([plan 0075](../exec-plans/active/0075-recipes-without-servings.md)) is the same door
  with nobody eating: how many (in halves, `1 batch`, `makes 80 g`), what the
  week's shop buys for it, what it is good till, and the recipe's optional
  ingredients; **Make on Sunday**. It leads for a recipe that says no
  servings, with *Eat it as a meal: set servings* under it; for any other
  recipe the meal leads, with *Nobody eating it? Make a batch ahead* under
  *Add*. On the Week it is a row under the day's meals, `AHEAD · Garam Masala
  · 1 batch · −`: the title opens the recipe, the count opens the sheet to
  change it, and `−` takes it off the day with an Undo, as if never made. The
  wide agenda reads `Garam Masala, made ahead`.

**The Week screen (week v3, design board "Week · v3"):** one screen, one
state. v2 split it into a presentation mode and an edit mode because "the mode
changes what a tap means"; v3 deletes the mode, because a row's three targets
say what each tap means without one.

- **A dish row is two lines:** the title with its eaters and — only when the
  override differs from the eaters' factor-weighted demand — a portions chip;
  beneath it the
  **cook marker**, read back off `buildCookPlan` for the same week (`cooks
  today · batch of 4` with the mini fresh→gone bar · `from Monday's batch` ·
  `Tuesday's freezer share ❄`); once anybody ticked the batch its cook day
  reads `cooked Fri`. A single-meal cook gets **no marker** until it is
  cooked — "cooks today" on every row is noise, and an absent second line
  collapses the row back to one; once ticked it reads `cooked Fri` as a batch
  of several does, since what it made is now in the fridge. The marker and the day's macro line are **never hidden**: v2's
  edit mode suppressed both, which blanked the numbers you were editing
  against.
  A meal eaten from food already cooked — planned from a leftover, or a
  later meal of a batch already cooked — carries no batch marker: it reads
  **`leftover`** where the marker sits, a tag in the fridge's green, or the
  freezer's blue with a ❄ when it is eaten from the freezer. One that no
  longer adds up keeps its colour and adds `not enough left` or `past its
  date` in amber, on amber's own ground; the plan is never edited.
- **A row's controls are the facts the row prints (E7).** The **title** opens
  the recipe it names. The **portions chip + eater avatars are one target**,
  opening a compact editor holding exactly those two fields — one target and
  not two, because the chip is drawn only when an override differs, so a
  chip-only tap would be missing from most rows and could never *set* a first
  override. The **`−`** removes the meal. Day · slot is not a printed value —
  a row's *position* is its day — so a meal is **moved by removing it and
  adding it again** through the picker's "already this week" quick picks.
- **Remove is undone, not confirmed (E3).** The `−` is muted, not red, and
  there is no confirm dialog: it would tax every removal to prevent a rare
  mis-tap. What makes it safe is an **undo toast** naming what would come back
  ("dinner · Ada & Jun · 1¾ portions"), because an undo you cannot audit is a
  promise rather than a control. This is the one deliberate exception to "no
  success toasts" — the toast is not reporting success, it is carrying the
  undo. **Undo restores the same row**, so whoever ticked it is ticked again —
  a partner's tick included, which this phone could not write back — and the
  toast says so (`Jun ate it`).
- **Who ate it is a tick on their avatar** (plan 0054). The row is
  unchanged; a member who said they ate the meal has a tick in place of their
  initial, in their own colour, visible to the whole household. The avatars still
  open the meal sheet, which — from the meal's own day on, for the member
  signed in on this phone, on a meal they are eating — leads with one
  question and two answers: **✓ Ate this** and **⇄ Something else**. Once
  answered it is one line saying which, with its time (`19:42 ›`, or `Thu
  19:42` on another day) that opens a date-and-time wheel, and a `×` back to
  the question. A tick is when it was
  made; one made after the meal's day defaults to that day at the tick's
  clock time. Nobody can tick for anyone else. A future meal's sheet is
  unchanged, and so is the sheet of a phone that does not yet know who it is
  (a token from before the claim, until it refreshes).
- **A meal from a leftover** says where it comes from on its sheet: its
  `leftover` tag, then `cooked Fri · freeze by Mon` while that is due, or
  `cooks Sat` while its cooking is not cooked yet. A cook day in an earlier
  week names it: `cooked last Sat`, then a date. A meal before its batch's
  cook day says nothing of the batch (never `from Saturday’s batch`). Before
  its day the sheet offers **Cook fresh instead**, one tap that takes it off
  the leftover: it is cooked, bought and costed again and the row's portions
  are free. A toast says so with an **Undo** that eats from the leftover
  again. From its day on it offers *Ate this* and *Something else*
  instead, never both.
- **Something else** opens the planning picker (recipes, bare items and a
  meal eaten out in one search), then a bare item's amount or a meal out's
  optional figures. Here the typed words can always be noted as they are,
  whatever they also match. Once said, the line reads `~~Ragù~~ → Pizza with
  work`, timed when it was said until changed, with a `×` to take it back;
  tapping it picks again. On the week, a swap in place of that person's
  initial **on every phone**, as a tick is; the title crossed out and
  `⇄ Pizza with work` under it **on their own phone only**. The strike says
  *you* did not eat it; Cook and Shop still say what was cooked and bought.
  Anyone else sees the swap on that avatar and a plain title, never what was
  had.
- **What was eaten sits above what was planned.** Once anybody ticks a meal,
  the week band (and the wide foot) leads with `EATEN · 2 940 kcal · 3
  meals` under the same lens, the sum of the ticked people's shares; a meal
  nobody ticked is out of that scope, never a zero. The day lines stay the
  plan.
- **One add door, in every state (E5).** `＋ add a meal` is the last row of
  every day card, sitting with the meals and **above** the day's total,
  because it adds a *meal*, not a number. On an empty day it is the same line
  saying `nothing planned`. It replaced v2's dashed edit-only box and its
  separate emptiness line, which were one door wearing two hats.
- **The test a target must pass** is not "is the row's tap unambiguous" but
  **"is the target drawn"**. That is why there is no long-press anywhere on
  this screen, and why the `›` went: it was drawn, but it announced *the row
  navigates* and so competed with the row itself.
- **The lens** (`Everyone · Ada · Jun`) sits with the numbers and **dims** the
  meals a person is not eating rather than removing them: a day somebody else
  cooks for themselves is not an empty day. It **opens on the person signed in
  on this phone**, because macros are read one body at a time — a household
  total of calories is a number nobody eats. `Everyone` is still a tap away
  (it is the household's cost to cook), and is where the lens rests only while
  the phone does not yet know who it is.

**On a wide screen (≥ 1024) the same week is one day beside the week that
scrolls.** A fixed 560 px **day pane** on the left draws ONE day at reading size
— today by default, or whichever day the agenda's `›` last pointed at, which is
view state and never persists. Each of its meals carries its slot, who is eating,
what cooks, its `−`, and one line of **its own macros as served to the eaters**:
the recipe's per-serving figure times the portions planned, read through the same
function the day total sums with, so a part and the whole cannot disagree. The
day's ledger is pinned to the pane's foot — `3 661 kcal · 3 meals` over
`protein 255 g · carbs 366 g · fat 145 g · fibre 76 g`, spelt out rather than in
the phone's glyph strip, because the pane has the room a 320 px line has not.

The **agenda** takes the rest and scrolls: seven day headings from the
household's first day, one energy line and its mandatory denominator under each,
and that day's meals as single lines under small-caps slot labels — wrapping
allowed, never truncated. An eater initial prints only where the meal is not for
everyone; every line keeps its `−` and every day its one `＋ add a meal`, in
every state. The batch story is deliberately **not** on the agenda: no cook
marker, no batch tick, no per-day grams. That relationship reads in the day pane,
one tap away, and in Cook — clarity was bought by moving it rather than by
repeating it seven times. Nothing is draggable, because the week still has no
**move**. The refusals are the phone's, in the phone's words, on both sides. A
narrower window gets the phone's list, unchanged.

**Made ahead** ([plan 0075](../exec-plans/active/0075-recipes-without-servings.md)) is Cook's last
section, phone and wide, whatever week is on screen: what was made ahead and
is still there today, soonest out of date first, `made 6 Sep · till 5 Mar`, or
in amber `made 1 Sep · past its date, 4 Sep`. A tap on the name opens the
recipe. A chip says `about 40 g left`, in the first way the recipe says what it
makes (`about ½ batch left` when it says none), and opens **What's left**: an
amount, in either of the recipe's units, and *Save*; none is *All gone*. Under
it is what is planned from the jar, `Fri needs 8 g · for Tue`, the short days
first and in amber, then `1 dish not counted`. **All gone** takes it off with
an Undo, and from that day recipes cook and buy for it again. The section is
absent while there is nothing in it.

**Leftovers** ([plan 0060](../exec-plans/active/0060-leftovers-fridge-and-freezer.md),
[plan 0062](../exec-plans/active/0062-leftovers-remembered.md),
board [`leftovers.html`](./board/leftovers.html)): what cooked food is in the
fridge and the freezer, put right whenever somebody looks. Nothing has to be
said on a particular day.

- **One door:** a fridge icon in the Week header beside Ask, at Ask's size
  and weight, on phone and wide alike, with a small dot while any row is past
  its date. The page is pushed (`/leftovers`); on wide it is the same page
  centred at 640. Cook's batch line is the other way in, to its own row.
- **Two shelves, Fridge then ❄ Freezer**, each soonest to go off first and
  past its date last. A row is one shelf of one cooking: the dish (or the
  household's own words) and its date — `till Sun` this week, `till next
  Sun`, else `till 15 Nov`, and `till Jan` in the freezer; its age (`added
  today`, `4 days`, `2 wk`) for a row with no date — then an **`N left`
  chip**, what is in the box, and what is planned from it: `for Sun`, or,
  for meals it reaches only from the freezer, `❄ freeze by Mon for Wed`
  until Mon. Two rows of one dish say their cooked day (`cooked Sun`).
- **A dish counts as a whole.** A meal takes from its own cooking first,
  then from the household's other cookings of the dish, fridge before
  freezer, soonest to go off first, only those good on its day; the giving
  row says its share (`2 for next Tue`). Only what the household as a whole
  has not got is said in amber: `1 left · Wed needs 2`.
- **One day rule**, everywhere a leftover, a cook line or the picker names a
  day: `today`; a day of this week by its weekday; `next Tue`; `last Sat`;
  else `17 Nov`.

- **A fridge row starts from the ticks** (*What a cooked batch left over*,
  above). Its chip opens a **stepper** in its place: a whole portion a step
  (`1¾` steps to `1` or `2`), down to nothing, which takes the row off the
  page. **A count set by hand is a change**, the difference from what the
  box held (`cooking_change`): every tick or untick after it still adds or
  takes off, whichever meal it is on — set to 1, then untick Friday's 2, and
  it reads 3; tick it again and it is 1. Two phones correcting offline both
  apply. A meal nobody ticked stays in the box; a count never reads below
  nothing. A cooking not cooked yet is not on the page, even on its day.
- **Freeze** sits on an in-date fridge row of a freezable recipe or of
  words; **Froze it** on one past its date. Both move it to the freezer
  dated from its cook day.
- **Nothing clears itself.** A row past its date reads `past its date` and
  stays, so it can be seen and put right. One **Remove gone off** link sits
  at the foot of the page, under both shelves, while any row on either is
  past its date, clearing every one of them. **It is final:** the fridge
  part of a cooking said gone off never comes back, whatever is unticked
  after; a freezer part still in date that day stays on its shelf.
- **Undo, not confirm:** Freeze, Froze it and Remove gone off each raise the
  Week's `Done · Undo` toast, which puts the rows back as the page drew
  them. An Undo toast stays ten seconds, and a newer one takes its place.
- **＋ in the bar opens *Add a leftover***: a recipe found by title (only
  the titles the words hit) or the typed words themselves, **Fridge · Freezer**, portions, and **This week ·
  Last week · Earlier** (dated today, 7 and 14 days back). It covers food the
  app never saw: a pot cooked unplanned, a batch frozen without a word, food
  given to you.
- A row's **date** is its `since` plus the recipe's `keeps_for_days` in the
  fridge (a week when unknown) or `freezer_days` in the freezer (null: no
  limit). A row in words keeps one week in the fridge, then reads `past its
  date` and goes with *Remove gone off*; in the freezer it has only an age
  and is never past it.

**Macros on a set of meals — the rule (invariant 3 at a new scope):**

> A meal-set total shows the sum of the meals that **resolved**, is labelled
> with its **own denominator** (`1 of 2 meals`), and **names every excluded
> meal** in `incompleteNote`'s exact words. When **nothing** resolves, no
> number is drawn at all — the `incomplete` badge and the reasons, exactly as
> the recipe macro panel refuses. An **empty** set is a third state — `no
> meals` — never `0 kcal`.

This is not invariant 3 bending: on the recipe page the scope is fixed ("this
recipe's macros") and a partial sum lies about it, whereas here the scope is a
set of meals whose label states it and each meal is an independently honest
unit — the shopping list's doctrine. The teeth: the denominator is mandatory,
and an exclusion is *named*, not counted. Under **Everyone** an entry counts
`portions ?? |eaters|` servings; under a **person's** lens it counts only if
they are an eater, at their usual portion: their `portion_factor` in servings,
or — when a `portions` override is set — that override shared out in
proportion to the eaters' factors. An entry nobody is eating is excluded with a reason, never
divided by zero, and so is a recipe that says no servings (*servings not set*).
The week band is labelled **PLANNED**: it is the sum of what
is planned, not a daily target, so a week that only plans dinners averages a
dinner.

**What a thing costs (shipped):** a **price** is cents paid for a **stated
pack** — an event, at a store, on a date, kept as a line of a `receipt`; or,
for a row nothing has been paid for on a receipt, the row's own **base price**,
typed on the ingredient page and on no receipt. Every figure
is derived at read time (`77¢ / 100 g` is never written back), so a corrected
pack or discount moves every screen at once. Latest wins — no average, no sale
flag, no forecast. Money is integer cents; what was paid is the printed figure
less any discount. The doctrine is
[ADR-0017](../decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md).

- **A recipe costs its lines** (`Macros | Cost` on the same panel, the line
  toggle following whichever is up): each line's amount converted to its row's
  basis through the **same** conversion the macros take, times that row's
  latest price. Imprecise and optional lines are out by exactly the macro
  rule, and named. A line with no price, or no honest path from its amount to
  the basis, is **unpriced**: the recipe has no cost at all, the cells go, and
  the lines it is waiting on are named — a total that quietly skipped the
  tomatoes would understate the recipe by the tomatoes. The `UNPRICED` row
  names them in the page's order, each ingredient once, and says a reason
  only where it is not the label's own, in the macro reading's words for the
  same fix (`Cucumber · needs a piece weight`). The count beside the badge
  is the whole refusal; no line under it restates it.
  - **A partly priced recipe still says what it has reached**, as a floor:
    `at least $1.65 a serving · at least $6.60 the recipe`, each figure
    wearing its own `at least`, under the refusal rather than in place of it.
    A floor is a separate field, never a partial total, so nothing downstream
    reads it as a cost.
- **A week costs what its meals cost**, at the portions as planned and under
  the same lens as the macro line above it, with a **bare ingredient meal**
  costed from its own row and a meal **eaten out** passed over — neither a
  cost to cook nor a gap in one. A meal with an unpriced line drops out
  whole, so the band says `at least $71 to cook · 3 lines unpriced` whenever
  anything was left out and `≈ $71 to cook` when the week is whole.
- **A shop costs what is left to buy, at the cheapest seen:** the trip
  figure on the sync line, each open row carrying its own under the grams
  with where its price was seen (`$1.80 at Aldi`) and `no price yet` where
  there is none (see *Shopping list*). The basket's rows carry none — the
  line answers what is still ahead — and a walk holding a row nothing can
  price reads `at least $58 at the cheapest · 2 rows unpriced`.
- **`≈` means a summed estimate** and reads to the dollar; a figure read off
  ONE price prints to the cent with its chain behind it (`$6.58 · $1.10 /
  100 g · TJ's, Sep`). A floor wears neither: it says `at least` in words.
- **Prices are entered where the thing is**, on the ingredient page's Price
  group — see *Price is one group with two hosts* above — and every stored
  line is a tap back onto the sheet that entered it, to fix or to take back.

**Receipts (shipped):** photograph the till strip and the shop is kept whole.
Several photos are one receipt, joined **by position** — consecutive segments
of one strip, never by item identity — and the reading runs through the recipe
import's own pipeline and stage ladder
([`import-and-matching.md`](./import-and-matching.md)). The server returns the
store as printed, the paper's own date, its printed subtotal / tax / total,
and one line per row with the printed words, the cents, any attached discount
and a printed weight or rate where there was one.

- **The review is the same screen twice.** A scanned receipt and a kept one
  (`/receipts/:id`) open the same list of cards, and Save rewrites a kept
  receipt in place — the printed words and printed totals never move, because
  they are what the paper says. Money leads each card; the store is a chip
  word over the paper's header; the date is a door.
- **The lines' sum is held against the printed subtotal and the total less
  tax, and closes on either** — fees and tips sit under a subtotal, and
  savings can come off it — as a **flag, not a refusal**: a receipt whose
  join lost a line is still a receipt, and its printed total still stands.
- **A line is a price only when it says what the cents bought.** A matched
  food line with no pack is counted in the receipt and is simply not a price
  — the card asks for the pack. A line sold by weight prices itself from the
  printed rate; one with no printed weight opens on the size its printed name
  states (`64 fl oz`), else the pack its own printed words were last bought
  in, else asks. *Keep as a measure* mints a measure the household
  can also say on a recipe line — the pack carries over either way.
- **How many is the paper's, and is a door.** A count printed on the sub-row
  under an item rides on that line — `$23.92 · Tofu · 8 × block (16 oz) ·
  66¢ / 100 g` — and the COUNT chip beside PACK corrects it. It never rides to
  a twin, because a line that rang up four is not a line that rang up one.
- **A figure nobody could read holds Save**, loudly: it is not a free line.
- **A line the reader missed is added by hand.** The foot of the Lines list
  carries a dashed *add a line* on both hosts: the ingredient picker, then
  *What did this line cost?*, and the line lands open, matched, counting one,
  on the pack the row was last bought in. It stores no printed words, so the
  match memory learns nothing from it, two of them are never twins, and the
  card reads `added by hand`. Otherwise it is a line like any other: in the
  lines' sum, holding Save until it has a pack, and a price once it does.
- **One answer answers every line that is that line again.** Six identical
  tubs print six identical lines; the match, the pack, *Not food* and *it is
  food* land on every twin standing exactly where this line stands, and the
  card says `×6 on this receipt` **before** the doors. A correction to the
  paper — a re-read figure, a dropped duplicate — never rides along.
- **The vocabulary learns nothing from a receipt** (ADR-0004); what carries
  between shops is the household's own answers, the pack and the match —
  [import-and-matching.md §12.4.1](./import-and-matching.md#1241-what-the-household-itself-remembers).
- **The ledger** (`/receipts`) files kept receipts by the household's week and
  by store, spent against planned per week with a month line on top. Its door
  is in the **Shop's header**, beside the week switcher, always drawn. The
  ledger **scans**: **Scan a receipt** heads it, filled or empty, and Save
  comes back to it, where the new receipt has just filed under its week
  ([plan 0056](../exec-plans/active/0056-shop-refresh.md) R6).
- **The week band's second figure** — `$84.12 spent · 1 receipt · TJ's, Sun` —
  appears only when a receipt is dated inside the week on screen, and is a
  door onto the ledger. **Planned and spent are never reconciled:** the gap
  between them is the pantry filling or emptying.

**House rule — a screen never swaps itself out for a data condition (D5b).**
Chrome (header, switcher, tabs, lens, primary doors) always renders.
Emptiness is expressed *inside* the screen's own structure — a quiet line where
the content would be, on the row, card or section that is empty — and every
empty region carries the affordance that would fill it. A full-bleed
illustrated state is reserved for a screen with genuinely **no** valid action;
there are none in this app. Corollaries: an absence is written as an absence,
not a zero; and the first tap after "empty" lands where the user pointed, not
on a default. Applied to Week (the blank-week page is deleted; an empty week is
seven empty day cards, one `＋ Add the first meal`, and `copy last week` while
it has zero entries), to Cook and to Shop.

---

**Ask Ansi ([plan 0053](../exec-plans/active/0053-ask-ansi.md)):** a
speech-bubble icon in the bar of the recipe page, the Library, the Week, Cook
and Shop opens a sheet for questions, typed or spoken — *how much tamari?*,
*what's step 3?*, *start the simmer timer*, *make it 8 servings*, *open the
aioli*, *what's for dinner tonight?*, *what am I cooking on Sunday?*, *do we
need tamari?*, *what's left to buy?* — and for changes to the plan and the
list — *set all dinners next week to Hamburger Helper*, *move Tuesday's
curry to Thursday*, *I'm eating out Friday*, *copy last week*, *add milk to
the list*.
- **Ansi sees what you see, and says so.** A chip above the field names the
  recipe at the servings the stepper shows (**On: Ragù · serves 6**, or **On:
  Garam Masala · 2 batches**), or the
  tab and its week (**On: Week · week of 26 Oct**); its ✕ asks from nowhere.
  Dates are the app's: *next Thursday* is read off the household's own week,
  never worked out by the model. An answer names what it read (*3 tbsp tamari — Ragù,
  serves 6*), so a misheard word or a wrong recipe is visible.
- **Calories, macros and money are the screens' own.** *How many calories in
  this?*, *how much protein am I eating today?*, *how many calories this
  week?* (a per-day average), *what does this cost?*, *what will this week
  cost?*, *how much will the shop cost?*, *when did we last buy tamari?* —
  each figure is the recipe panel's, the Week band's or the Shop's, written
  in their words: a total that left something out names it, a cost with a
  gap reads *at least*, and nothing is estimated. A day or a week is the
  signed-in member's unless they say *we* or name someone. The cost to cook
  and the money spent are never reconciled, and a price's age is not said.
- **Short answers.** Amount first, as few words as will do. The recipe and
  servings the chip already shows are not said again; they are named only
  when the answer is about another recipe or another serving count.
- **Every number is the app's.** The model only chooses which recipe, line or
  step a sentence means; the amount is scaled and printed by the same Dart the
  page uses. A line with no number is said as written, and a unit the recipe
  does not use is refused rather than converted.
- **On this phone, at once:** a step's own timer, the stepper of the recipe
  on screen, or opening another recipe. A plain timer no step prints is
  refused.
- **Shared data, only on Confirm.** A change to the plan or the list is a card
  in the sheet listing every row it touches — *Mon 26 Oct · Dinner ·
  Hamburger Helper · replaces Ragù* — with **Confirm** and **Cancel**. Nothing
  is written before Confirm; Confirm writes the whole card or none of it, and
  a meal someone edited after the card was drawn refuses it, so Ansi reads
  the week again. A named meal is a recipe of that exact title, else an
  ingredient of that exact name, else Ansi asks — offering near names or a
  meal eaten out — and never invents a recipe. *I* is the member signed in on
  the phone — the token's `member_id`, else the account's name for a session
  from before that claim. For a meal still to come, *I'm eating out* takes
  them off that meal's eaters, and a meal left with no one eating it is
  removed, as the card says. For a meal today or earlier, *I'm eating out* or
  *I had something else* says what **they** had instead (plan 0054): the
  plan is left as it is, the card reads *Simon had Pizza (eaten out)
  instead*, and Confirm writes it as the Week's own *Something else*
  does. *Make a batch of garam masala on Sunday* is a row nobody eats (*Sun 25
  Oct · Ahead · Garam Masala · 1 batch*), and *we're out of garam masala* says
  the jar is all gone. Ansi can say about how much is left in one; putting that
  right is Cook's. Ansi never says it for another member. An ingredient meal
  or a top-up carries the amount said, else the ingredient's usual one — the
  same the Week's and the Shop's sheets open on — and the card says which
  (*1 pot (150 g) each · as last time*); with neither, Ansi asks how much. Ansi does not edit recipes or ingredients or tick off the list,
  and says so.
- **Voice is the phone's own.** A spoken question is sent when you pause; the
  answer to a spoken question is read aloud, a typed one is not, and the
  speaker icon cycles that. When Ansi answers a spoken question with one of
  its own, the mic opens for your reply once it has asked — no second tap. No audio leaves for Ansi's servers.
- **The conversation stays on the device**, clears after 30 idle minutes or a
  restart, and needs a connection: offline, a question fails with a sentence.

## 6. Data sources

| Need | Source | License |
|---|---|---|
| Macros / canonical ingredients | USDA FoodData Central (Foundation Foods + SR Legacy) | CC0 |
| Volume↔weight density | FDC food portions, and the household's own curated values (the seed is an export of a live household, and derives nothing) | CC0 / the household's |
| Barcode → product (shipped, step 8.5 — on-device lookup, prefills a draft and never completes a row) | Open Food Facts | ODbL (credit shown in the app) |

---

## 7. Build sequence (reordered for meal-planning core)

1. **Unit + ingredient data model** (seed USDA, wire conversions incl. density)
2. **Single-user recipes** (create → group ingredients → scale → beautiful recipe page)
3. **Recipe books + user-defined sections**
4. **Week planning** (single-week grid; multiple entries/slot; eaters; copy-last-week)
5. **Batch cook plan** (aggregate by recipe; shelf-life clustering into cook sessions; adjustable cook day; whole-ingredient scaling)
6. **Shopping list from cook plan** (contributions per cook_session → aggregation → provenance → check-off + manual top-up)
7. **Sync layer** (PowerSync + household + offline queue) — can begin in parallel once the schema in 1–6 stabilizes
8. **AI/deterministic import** (JSON-LD → photo → reconciliation → stub queue)
8.5. **Ingredients manager** (the vocabulary gets a screen: browse/search, the
   flesh-out form owning `allowed_units`/density/macros/name, confirm a stub,
   add from barcode)
9. **Computed macros in UI** (stretch; "incomplete" when stubs present)
10. **Web UI** (stretch; nearly free given Flutter)
11. **Anti-waste extras** (stretch; freezer-aware batching, variety/monotony warnings, package-size flags)

---

## 8. Remaining open questions (low priority)

- [x] Per-entry `portions_override` for big/small appetites, or `|eaters|` only?
      → **both:** `plan_entry.portions` defaults to `|eaters|`, overridable (step 4).
- [ ] Can a recipe belong to multiple books? (v1 assumes one)
- [x] Meal slots: fixed set or fully user-definable? → **user-definable** free
      text, with Breakfast/Lunch/Dinner offered as defaults (step 4).
- [x] Freezer-aware batching in v1 or stretch? → **v1** (step 5): a freezable
      recipe's distant instance merges into one cook session (cook once, freeze
      the far share) rather than splitting.
