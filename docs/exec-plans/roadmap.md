# Roadmap — what is next, and what shipped

The numbered build sequence (spec §7, reordered around the meal-planning core)
ran to step 9 and is finished; step 10 has since shipped and step 11 stays
stretch. The unit of work now is a **plan** — one file in
[`active/`](./active), moved to
[`completed/`](./completed) when it lands. Read **Next** before starting. The
tables below are an index: one line on what exists and which plan bought it.
The detail is in the plan; the landing dates are in the
[cloud ledger](../cloud-setup.md#last-verified-ledger) and the
[tag table](../release.md#3d-tags-shipped), not here.

## Next

1. Plan 0050's phone test: a timer ringing locked and killed, its notification's
   Stop and +1 min, and the exact-alarm ask on Android 14+.
2. Plan 0051's simulator smoke for the ⋯ menu's *Share link* and *Stop
   sharing* — the one check the share link shipped without.
3. Plan 0052's simulator run of the recipe page's pencil (`recipe_editor`,
   `nested`), and the owner's look at the regrouped ⋯ on a phone.
4. Plan 0053's phone checklist for Ask Ansi (in its *Handover*), on both
   phones on `v0.31.0`, with slice 2's paid eval (`run_ask_live.ts`, 40 cases)
   run first — it was not run before the deploy.
5. [Plan 0054](./active/0054-eaten-vs-planned.md), eaten vs planned —
   shipped in `v0.32.0`. Phase 4 (Health Connect) wants its phone checklist
   on an Android phone, and Ask's `had_instead` its paid eval
   (`run_ask_live.ts`).
6. Step 11 (anti-waste): [plan 0059](./active/0059-use-it-up.md), *Use it
   up* — shipped in `v0.37.0`; the owner's look on a phone, then the plan
   moves to `completed/`.
7. Step 11, continued: [plan 0060](./active/0060-leftovers-fridge-and-freezer.md),
   *Leftovers* — one page for the fridge and the freezer behind a Week
   header icon; nothing clears itself. Designed and drawn as proposed; it
   replaces plan 0059's Cook question and fridge-only leftovers. Shipped:
   the readers in `v0.38.0`, the page, planning from both shelves and Cook
   no longer asking in `v0.39.0`; the owner's look on a phone, then the plan
   moves to `completed/`.
8. Step 11, continued: [plan 0061](./active/0061-leftovers-by-the-ticks.md)
   and [plan 0062](./active/0062-leftovers-remembered.md), *Leftovers by the
   ticks* and *remembered* — shipped in `v0.40.0`; the owner's look on a
   phone, then both move to `completed/`.
9. The Shop's phone check on `v0.35.0`: plan 0055's pass at home (two
   phones, one pass) and plan 0056's refreshed list, search field and
   cheapest prices.

10. [Plan 0063](./active/0063-optional-items.md): the owner's look at
    optional ingredients on a phone, then the plan moves to `completed/`.
    [Plan 0064](./active/0064-receipts-by-email.md) (receipts by email) waits
    on a real saved order file and [plan 0065](./active/0065-spend-and-stores.md)
    (Spend and Stores) on one price ruling; both are drawn as proposed and
    unbuilt.

11. [Plan 0068](./active/0068-households-and-homes.md): one household, many
    homes, and the household's own Claude key (ADR-0020) — the reader release
    shipped as `v0.44.0` with plan 0069's tour; then its owner gates (the
    owner's key paste, unsetting the shared key), and the writer release
    `0064` follows the plan's ship order.

12. [Plan 0070](./active/0070-feast.md), *Feast*: several recipes on one
    Week meal become one plan for the day, written by an agent, checked by
    the app and cooked from a timeline. Slices 1–7 shipped as `v0.45.0`;
    slices 8 (timers by push) and 9 (planning on the server) as `v0.46.0`.

13. [Plan 0072](./active/0072-feast-planning-online.md), *Feast planning
    online*: the device starts, reads and answers a planning run by calling
    the server, never from its synced copy, so a cold open cannot start or
    replace a run, and the server keeps one run going per feast and
    refuses edits to a feast while it plans; with Android's notification
    ask on first launch. Shipped as `v0.47.0`.

14. [Plan 0073](./active/0073-web-new-release-reload.md), *The web app
    notices a new release*: the web build stamped with its release, a check
    on returning to the front, every half hour and on a refused write, a
    reload on its own at a safe moment (else a strip), and script addresses
    that carry the release so the reload runs the new code. Built with the
    spinner fix. Shipped as `v0.48.0`.

15. [Plan 0075](./active/0075-recipes-without-servings.md), *Recipes without
    servings*: Serves becomes optional, one rule for clearing it and MAKES,
    then a batch made ahead on a day with nobody eating it. The first half
    is built; the batch made ahead is designed.

The web app is served from GitHub Pages ([release.md §6.1](../release.md#61-the-host));
one browser sign-in on it is still to be walked.
The seed is the owner's own vocabulary and a reseed follows his rows, so no
operator statement is owed there.

## On main, not yet tagged

Nothing.

## Shipped

Rows in the order they shipped. `#` is the spec §7 step where a row is one;
a field-test round or a sweep has none. The tag is the first release that
carried the row. (Plans written before this index call rounds two to four,
Library v3 and Week v3 "steps 8.9–8.13"; they are the `v0.3.0`–`v0.5.0`
rows below, in that order.)

| # | What | Tag | Plan |
|---|------|-----|------|
| 1 | Unit system + ingredient data model — families, conversions, density | `v0.1.0` | — |
| 2 | Single-user recipes — create, group, scale, the recipe page | `v0.1.0` | [0002](./completed/0002-single-user-recipes.md) |
| 3 | Recipe books + user-defined sections | `v0.1.0` | [0003](./completed/0003-books.md) |
| 3.5 | Test harness + doc hygiene — repo tests on a real `PowerSyncDatabase` | `v0.1.0` | [0004](./completed/0004-test-harness-and-doc-hygiene.md) |
| 4 | Week planning — the grid, eaters, the two-step add flow | `v0.1.0` | [0005](./completed/0005-week-planning.md) |
| 5 | Batch cook plan — shelf-life clustering, freezer merge | `v0.1.0` | [0006](./completed/0006-batch-cook-plan.md) |
| 6 | Shopping list derived from the cook plan, with provenance | `v0.1.0` | [0007](./completed/0007-shopping-list.md) |
| 7 | Sync layer — PowerSync, the household JWT claim, the upload queue | `v0.1.0` | [0008](./completed/0008-sync-layer.md) |
| 7.4 | Post-step-7 hardening sweep — jsonb round-trip, tombstones, races | `v0.1.0` | [0012](./completed/0012-hardening-sweep.md) |
| 7.5 | Cloud verification & seeding — read-only health checks, versioned streams | `v0.1.0` | [0009](./completed/0009-cloud-verification.md) |
| 7.6 | Ingredient measures & portions — the honest count↔mass bridge | `v0.1.0` | [0010](./completed/0010-ingredient-measures.md) |
| 7.7 | Picker uplift — both pickers redesigned, unit chips over the keypad | `v0.1.0` | [0011](./completed/0011-picker-uplift.md) |
| 7.8 | Unit admission — per-ingredient `allowed_units`, density unlocking both families | `v0.1.0` | [0013](./completed/0013-unit-admission.md) · [ADR-0008](../decisions/0008-unit-admission-model.md) |
| 8 | Import — intake → extraction → deterministic match → review → commit; four lanes and an integration | `v0.1.0` | [0014](./completed/0014-import-foundation.md) · [0015](./completed/0015-import-extraction.md) · [0016](./completed/0016-import-matching.md) · [0017](./completed/0017-import-client.md) · [0018](./completed/0018-import-benchmark.md) · [0019](./completed/0019-import-integration.md) |
| 8.5 | Ingredients manager — the vocabulary's own screen, the flesh-out form, barcode add | `v0.1.0` | [0020](./completed/0020-ingredients-manager.md) |
| 9 | Computed macros in the UI — the recipe page's per-serving panel, `incomplete` when a stub is in | `v0.1.0` | — |
| 8.6 | Nested recipes — a recipe as an ingredient, with yield and batch math | `v0.2.0` | [0021](./completed/0021-nested-recipes.md) |
| 8.7 | `piece` is an admission fact, not a runtime guess; the seeded curation pass | `v0.2.0` | [0022](./completed/0022-piece-curation.md) · [ADR-0010](../decisions/0010-piece-is-an-admission-fact.md) |
| — | Polish pass — navigation v2, search v1, Library v2, Week v2, editor v2, errors & sync health | `v0.2.0` | [0022](./completed/0022-polish-pass.md) · [0033](./completed/0033-library-v2-decisions.md) |
| — | Field test, round two — the import→macros seam, curated default measures | `v0.3.0` | [0024](./completed/0024-field-test-round-two.md) · [seam decisions](./completed/0024-seam-decisions.md) |
| — | Field test, round three — eight fixes from a week on `v0.3.0` | `v0.4.0` | [0025](./completed/0025-field-test-round-three.md) |
| — | Field test, round four — per-serving macros, the USDA match shown, a usual portion per person | `v0.5.0` | [0027](./completed/0027-field-test-round-four.md) |
| — | Library v3 — the Library's menus become rows and doors; the account page exists | `v0.5.0` | [0028](./completed/0028-library-v3.md) |
| — | Week v3 — no edit mode; every tap on the week grid has its own drawn target | `v0.5.0` | [0031](./completed/0031-week-v3.md) |
| — | Ingredient detail v2 — the flesh-out form ranks its fields instead of listing equals | `v0.5.0` | [0032](./completed/0032-ingredient-detail-v2.md) |
| — | Smoke split — one simulator file per flow, each provisioning its own household | `v0.5.0` | [0026](./completed/0026-smoke-split.md) |
| — | Debt pass — the server-side rule divergences, the measures rollout | `v0.5.0` | [0023](./completed/0023-debt-pass.md) |
| — | One save, one write — the New-ingredient sheet dissolves, and nothing matches to USDA on its own | `v0.5.0` | [0029](./completed/0029-one-save-one-write.md) · [ADR-0011](../decisions/0011-one-save-one-write.md) |
| — | State-of-the-world sweep — comments, docs, board, tests, UI anatomy | `v0.5.0` | [0030](./completed/0030-state-of-the-world-sweep.md) · [findings](./completed/0030-review-findings.md) |
| — | Field test, round five — fifteen owner notes off a photo import and a week of use; seven plans in parallel lanes | `v0.6.0` | [0034](./completed/0034-import-review-editable.md) · [0035](./completed/0035-line-ergonomics.md) · [0036](./completed/0036-ingredient-entry-and-units.md) · [0037](./completed/0037-library-rows.md) · [0038](./completed/0038-plan-an-ingredient.md) · [0039](./completed/0039-vocabulary-round-five.md) · [0040](./completed/0040-usda-provenance-and-edits.md) · [ADR-0012](../decisions/0012-tsp-mates-cup.md) |
| — | Field test, round six — four owner notes, the all-to-all unit rule, the vocabulary unit audit; the cloud database rebuilt from scratch | `v0.7.0` | [0041](./completed/0041-vocabulary-unit-audit.md) · [ADR-0013](../decisions/0013-mass-ladder-symmetric.md) · [ADR-0014](../decisions/0014-all-to-all-admission.md) |
| — | A piece weight is a row fact — a number on the row unlocks `piece`, and "Counts as" retires | `v0.8.0` | [0042](./completed/0042-piece-weight.md) · [ADR-0015](../decisions/0015-piece-weight-is-a-row-fact.md) |
| — | Four owner notes — a camera door on the import form, an ingredient's name on a line opens its page, a chip's new word keeps the sentence's case, a per-line macros toggle on the recipe page | `v0.9.0` | — |
| — | The ingredient page reads before it edits — a fact sheet with Edit behind the menu, every default-unit chip live, a typed name tidied on leaving the field with the change told | `v0.10.0` | — |
| — | Five owner notes — Title Case for every name kind, the default-unit row shows only what the row can say, a new ingredient saves complete or not at all, a beverage label lands per 100 ml, a photo import waits behind a stage ladder; then two barcode fixes | `v0.11.0` – `v0.11.2` | — |
| — | The serving, redrawn — any kitchen unit per serving, a density stated with an amount, the label's figures printed first, a scan seeding the serving, fibre as the optional fifth macro; then three inline-height fixes | `v0.12.0` – `v0.12.3` | — |
| — | Field test, round seven — kitchen fractions, one amount-and-unit control, measures edited in place, one name namespace, the import cascade batched and its reading streamed, the shop buying in the measure asked for, the seed as the owner's own snapshot, a recipe varied for one week. Migration `0040` | `v0.13.0` | [0043](./completed/0043-week-variant.md) |
| — | Field test, round eight — one unit chip at one height everywhere, forms reopen as entered, the USDA door where it is needed, "Edit for this week" beside a planned recipe, the import function streaming behind heartbeats, the units ladder applied once to the owner's vocabulary | `v0.13.1` | — |
| — | Field test, round nine — the import reading marker and checklist tidied, an optional line's tag is the week-mode switch, the learning loop refuses a whole printed line as a name | `v0.13.2` | — |
| — | Round ten — the recipe page up-levelled (method chips as word + amount, digit step numbers, fraction glyphs, a line's macros in the panel's order) and optional as the cook's decision: opened from a week, the page's `optional` tag is the switch, the shop's echo names are doors, and an optional sub-recipe is cooked only when the week includes it. No migrations | `v0.14.0` | [0044](./completed/0044-recipe-page-and-optional.md) |
| — | The retire guard — an ingredient is retired only when nothing live names it, refused in the app and in the database; a line already left at a retired row is shown by its last name and repairable wherever it appears. Migration `0041` | `v0.14.0` | — |
| — | The retired default-measure column, trigger, index and backfill are dropped; `ensure_onboarded` stops carrying a value nothing reads. Migration `0042` | `v0.14.0` | — |
| — | Round eleven — a flagged import amount prints empty with the source line beside it; the editor's line opens into the review's card so a note, the optional flag and the amount are set in one place; a household picks the day its week starts, a flip re-homing every planned week on the server. Migration `0043`, on cloud | `v0.15.0` | [0045](./completed/0045-field-test-round-eleven.md) |
| — | An empty shelf's two doors carry their book, so a recipe started there files onto that shelf; the Makefile shells the pinned Supabase CLI by path | `v0.14.0` | — |
| — | The seed follows the owner's rows again — Ginger's inch piece at 7 g, both can measures on Canned Diced Tomatoes, the Persian cucumber measures, Sauerkraut admitting to-taste. Reseed on deploy | `v0.14.0` | — |
| — | Field test, round twelve — ticked items gather in one basket section at the foot of the shop, a meal's slot is a field of its editor and the add flow defaults to the day's first unfilled slot (Snack joins the four), a piece-weighted row is bought in pieces on the shop and the basket keeps its aisles, a measure that weighs a piece is the row's word for one at every door (ADR-0016; existing lines re-pointed on cloud by hand), and the last tick on this phone bursts confetti of the food itself. No migrations | `v0.16.0` | [0046](./completed/0046-field-test-round-twelve.md) · [ADR-0016](../decisions/0016-a-measure-that-weighs-a-piece-is-its-word.md) |
| — | Three owner notes on round twelve — the week's day foot and band read in the ingredient line's grammar with every unit glyph centred on the digits, the confetti plays on every finishing tick, and the camera door photographs page after page | `v0.16.1` | — |
| 10 | Wide screens — one file reads the viewport and one wrapper applies the measure, a sidebar and rail stand beside the content with sheets as dialogs, and each view that earns the width takes it: Cook as one schedule sheet on a shared seven-day axis, the Library as an open ledger, the Week as today beside the week's agenda, the recipe page and its editor in two columns, the import review with the page beside the lines and the current line's span lit, the Shop with a provenance pane, the vocabulary in two panes. Every glyph control answers a pointer through one style, the URL is the route, and the browser build ships from CI. **Deferred:** the phone's 44 px touch targets (mouse-only for now), mouse drag-to-scroll, the Week band's wide home, and the lit span, which waits on a `deploy-supabase` run — `import-recipe` changed additively. No migrations | `v0.17.0` | [0047](./completed/0047-wide-screens.md) |
| — | Field test, round fourteen — the wide Week redrawn as a small agenda at left (every meal in one mono run, the phone's macro strip per day, the week's band at the foot) beside the day at the phone's meal size with one add door; the serif's five named sizes with a guard; the vocabulary's wide pane without a loading header, its pick in the URL and its lit row on screen; the servings scaler, the search field and the Shop's sync line each fixed once; and a method chip or step struck off while cooking. No migrations | `v0.18.0` | [0048](./completed/0048-field-test-round-fourteen.md) |
| — | Food cost, phase one — a price is a row fact with history (cents for a stated pack, in the words it was bought in, at a store, on a date; a hand-typed price is a one-line receipt) with an edit and delete door on every row, and a recipe, the week band and the shop read what their lines cost at the latest price: the recipe panel flips between Macros and Cost, one `Show line figures` toggle follows it, a planned snack costs what its row costs, and an unpriced line is named, never zeroed. ADR-0017. Migrations 0044, 0046 | `v0.19.0` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) (phase one) · [ADR-0017](../decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) |
| — | A meal eaten out — a third kind of planned meal: its words, its eaters and the per-portion macros when they were stated. It fills its slot, is neither cooked nor bought, and counts in the day only as stated; every derivation branches on the kind, held by a seam test. Also: the picker says what a missed search missed, and every type role names its face. Migration 0045 | `v0.19.0` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) (phase three) |
| — | Food cost, phase two — a photographed receipt reads through the recipe import's own pipeline and is confirmed line by line: money first, the store as a chip word over the paper's header, the receipt's own date, and the lines' sum held against the printed subtotal as a flag rather than a refusal. A by-weight line prices itself; one with no printed weight opens on the pack that row was last bought in, and *keep as a measure* is the one tap that mints a word. No alias is learned. Save writes one receipt and every line it kept; the ledger files by the household's week and store, and the week band gains its second figure. Taking a price back on a photographed line clears its price facts and keeps the line. No migrations | `v0.20.0` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) (phase two) |
| — | Food cost, the first feedback pass — the owner's own 29-line strip read back: a dashed date parses, a paper with no printed subtotal holds its lines against the total less tax and says so on the join card, an unmatched card is titled by the printed name alone, Bought is a calendar door, PRICE is a chip on every open card, and one screen serves a saved receipt — the review on its rows, Save rewriting them in place, delete under it. The twins of a line on the same receipt take its answer with it. The household's own saved lines are the match memory, recalled by printed name and taught to no alias, and the pack pre-fills under those same words rather than the row. *Keep as a measure* names the word it buys and the household's own style for writing one, with one authoring rule wherever a label is typed and a word that states its size stating it once. The unit picker drops the serving, opens on its first chip and leads with the imprecise default; a measure that lands leaves the form ready for the next, keeping the unit it was weighed in; the ingredient editor carries the Price group; and any aggregate that left a whole meal out says `at least`. Migration `0047` | `v0.21.0` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) (feedback pass) |
| — | A recipe's own word for a share of what it makes, the **reader** half — a recipe coins a named amount (`blob` = 15 g), each measure carrying its own unit and refused while the recipe states no `makes` in that unit's family; a component line is denominated in a unit *or* in one of those words, and a measured line is read, costed, cooked and shopped in the word it was written in, never silently re-denominated. The component chip row leads with the recipe's own words, and the data layer says what a word is rather than how many fit. No authoring door: a build older than `v0.22.0` fails on a component line whose `unit` is null, so the readers shipped a release ahead. Migration `0048`, on cloud with its sync stream | `v0.22.0` | [ADR-0018](../decisions/0018-a-recipe-measure-is-a-named-amount.md) |
| — | A learned alias names a thing, not a decision — a decision word is matched with a plain pattern and the import's learning loop refuses it, held by a seed guard that allows no decision-shaped row; and the seed is the owner's cleaned household again, its packaging labels in the house style `pack (N oz)` (323 ingredients · 326 measures · 157 aliases). Reseed on deploy | `v0.22.0` | — |
| — | A recipe's own measures, the **authoring** half — the editor's MEASURES group sits under what the recipe makes, and the component amount sheet picks a measure or coins one behind its `+` wherever a component's amount is edited. Every phone in the household must already be on `v0.22.0` or later. No migrations | `v0.23.0` | [ADR-0018](../decisions/0018-a-recipe-measure-is-a-named-amount.md) |
| — | The review's fixes — a recipe measure's unit must be in a measuring family, a coined measure returns to the amount, a measured line resolves its word by id; a receipt edit tombstones only the lines it dropped and a failed write keeps the review. Migration `0049` | `v0.23.1` | — |
| — | A receipt line carries a count — a count sub-row belongs to the line above it, and a price is paid ÷ (count × pack). Migration `0050` | `v0.24.0` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) |
| — | A receipt line the reader missed is added by hand; it stores no printed words, so the match memory learns nothing from it. No migrations | `v0.24.1` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) |
| — | The ingredient form reads a nutrition label off a photo as a draft (the `read-label` function, figures as printed, never computed), and receipt names keep every printed word. No migrations | `v0.25.0` | — |
| — | A label read blocks the form behind a progress screen and sets the density from the serving line; a density reads back as said; a typed price is the row's base price, never a receipt, and a cost is the newest receipt price, else the base price. Migrations `0051`–`0053` | `v0.26.0` | — |
| — | A receipt's time moves as well as its day — the Bought sheet holds a 24-hour clock under the calendar, and a moment later than now is refused. No migrations | `v0.26.1` | [0049](./completed/0049-food-cost-receipts-and-meals-out.md) |
| — | Timers on the recipe page — a timer chip starts at the middle of its range and counts in the step; a dock on every screen with the recipe's whole title and +N, the list in the wide sidebar; a due band that rings a minute; scheduled notifications with the phone asleep; Keep screen on in the page's menu. Also the receipts ledger reading the app's day | `v0.27.0` | [0050](./active/0050-recipe-timers.md) |
| — | A recipe's share link — *Share link* and *Stop sharing* in the recipe page's ⋯ menu; a public, read-only page on `getansi.app` rendered by the app's own Dart compiled to JS (the `share-recipe` function behind the `ansi-share` Cloudflare Worker), with nested sub-recipes, macros, a servings stepper, timers and JSON-LD for Import. Also a line said in a recipe's own word scaling with servings. Migration `0054`, on cloud | `v0.28.0` | [0051](./active/0051-recipe-share-link.md) |
| — | The web build reads the Pages site's address and builds for its path, so the app can be served on `app.getansi.app` with no workflow edit. No migrations | `v0.28.1` | — |
| — | A pass over buttons and menus — the recipe page's Edit is a pencil in the bar (from a week it offers both edits side by side); every ⋯ groups its items, with Delete last, alone and in Ansi's own red; Move up / Move down only where they move something, and the week menu's duplicate *Jump to today* gone. Also toasts swipe away sideways as well as down. No migrations | `v0.29.0` | [0052](./active/0052-buttons-and-menus.md) |
| — | Ask Ansi, slice 1 — a question about the recipe on screen, typed or spoken, answered from the app's own scaled lines and steps through the `ask` function, every number out of a tool result; a step's timer, the servings stepper and opening another recipe as on-phone actions; answers read aloud. Also a week-only row's nutrition and a receipt line's pack size. No migrations | `v0.30.0` | [0053](./active/0053-ask-ansi.md) |
| — | Ask Ansi, slice 2 — the door on the Library, Week, Cook and Shop tabs too; questions about the week, the cook plan and the list (*what's for dinner tonight?*, *what am I cooking on Sunday?*, *do we need tamari?*); and changes to the plan or the list — set a week's dinners, move a meal, *I'm eating out Friday*, copy last week, add to the list — each a card the member confirms, written in one transaction that refuses a meal edited meanwhile. The `ask` function redeployed first. No migrations | `v0.31.0` | [0053](./active/0053-ask-ansi.md) |
| — | Ask Ansi's figures — calories and macros for a recipe, a day or a week (the speaker's by default, a week as its per-day average), the cost of a recipe, a day or a week beside what its receipts say was spent, the Shop's trip estimate, and an ingredient's latest purchases; each the screens' own figure in their words. The `ask` function deployed first. No migrations | `v0.32.0` | [0053](./active/0053-ask-ansi.md) |
| — | Eaten vs planned — tick the meals you ate (a tick on your avatar, *I ate this* in the meal sheet with its time, an EATEN line on the band); say what you had instead (the planning picker, shown on your own phone only), in the sheet or to Ask (*I ate out last night*); once a batch's days are over, Cook asks what became of its leftovers (Kept · Binned · Eaten); and on Android, one switch in Account sends what you ate to Health Connect (write-only, not yet tried on a phone). Undo after `−` restores the same meal. Migrations `0055`–`0057`, on cloud | `v0.32.0` | [0054](./active/0054-eaten-vs-planned.md) |
| — | Already got it — a pass at home says what is already in the cupboard, all of a row or an amount; a part-have shortens the row, a whole-have moves to *At home*. Migration `0058` | `v0.34.0` | [0055](./active/0055-already-got-it.md) |
| — | The Shop refresh — a row leads with what you buy and opens its breakdown from the amount; the basket, *At home* and the plan's notes fold; a `To buy · At home?` toggle and one search field at the top; scanning on the receipts ledger; a row priced at the cheapest seen in 90 days, by store. Also an offline token refresh kept off the crash toast | `v0.35.0` | [0056](./active/0056-shop-refresh.md) |
| — | Use it up — the picker leads with last week's cooked leftovers still good for the day (a meal from one is not cooked, bought or costed again) and the recipes that would use the most of last week's spare fresh food, scored by what the amounts they use cost; the Shop offers that spare as at home, in the row's own words; Cook asks *Binned · We ate it* once a leftover is past its use-by. Migration `0059` | `v0.37.0` | [0059](./active/0059-use-it-up.md) |
| — | Leftovers, the reader half — migration `0060` (`leftover`: a fridge or freezer row, and `plan_entry.from_leftover`, a meal eaten from one), a meal from a row never cooked, bought or costed again, and the one seam that merges cooked batches with stored rows. No screen writes a row yet; both phones need this build before the next. Also the Week lens opening on the member signed in | `v0.38.0` | [0060](./active/0060-leftovers-fridge-and-freezer.md) |
| — | Leftovers, the writer half — the Leftovers page behind a fridge icon in the Week header (fridge and freezer, a count corrected on the row, Freeze · Froze it · Gone · Clear all, *Add a leftover* in a recipe or your own words; nothing clears itself, a row past its date says so), *Use up* from both shelves, *Frozen · Cook fresh* on the confirm sheet, the Week's `leftover` tag blue from the freezer, and Cook no longer asking | `v0.39.0` | [0060](./active/0060-leftovers-fridge-and-freezer.md) |
| — | Leftovers by the ticks, remembered — no tick means you didn't eat it, the cook day is the earliest ticked day, each cooking is a saved record that meals link to (ticks, corrections and freezes sum to what's left), From leftovers · Cook fresh whenever a pot exists, a pot picked for next week bought once, a dish counted whole across its pots, Undo on the Leftovers actions, recipes opening at the cooking's amount. Migration `0061` on cloud | `v0.40.0` | [0061](./active/0061-leftovers-by-the-ticks.md), [0062](./active/0062-leftovers-remembered.md) |
| — | Five field bugs — a receipt keeps a weight whose rate is printed with its unit, its sum closes on the subtotal or the total less tax, and a pack of one states its size; the Shop's notes wrap; a leftover reads the choices of the week that cooked it. No migrations | `v0.41.0` | — |
| — | Optional ingredients, chosen in the recipe — each quotes the step that uses it, the method greys what was not picked, the Shop never says optional, and a copy of last week carries the ticks. No migrations | `v0.41.0` | [0063](./active/0063-optional-items.md) |
| — | Scaled amounts a measuring set holds — off its own servings a spoon rounds to eighths of a teaspoon, halves of a tablespoon, quarters and thirds of a cup, stepping down a spoon when too coarse, and a crumb is a pinch; the scaler says servings only, steps a part portion to the whole either side, and takes a typed amount. No migrations | `v0.41.0` | — |
| — | Optional ingredients as ordinary rows — where a week owns the recipe page an optional line stays in its own group, its `optional` pill the switch. No migrations | `v0.42.0` | [0063](./active/0063-optional-items.md) |
| — | A step's own amount — the can of water as an `amount` step token that scales with the servings and is never bought or counted, marked with *To amount* or *＋ amount* in the method editor; import never marks one, and an unknown token reads as its words. No migrations | `v0.42.0` | — |
| — | Recipe import on Claude Haiku 5.5, thinking off — the prompt retuned on corrected gold (line-F1 about 99% against 98%, fewer dangerous errors, a seventh of the cost), a printed lemon volume winning when the zest is used too, a mixture's later name never a chip; receipts and labels stay on Haiku 4.5. The household's cleaned vocabulary as the seed (327 ingredients). No migrations | `v0.42.0` | — |
| — | Cook says a part batch in portions, never its factor — the whole-batch switch reads `1¾ portions`, not `×0.44 exact`; a cooked tile's head and the wide sheet's tick say portions too, and only whole batches read `×2`. No migrations | `v0.42.1` | — |
| — | Scaled step amounts read as said — the step's own word agrees with its figure (2 mugs, ½ can), a spoon amount from half a cup is said in cups, a vague word never scales, and an amount with no word swaps only its number. No migrations | `v0.43.0` | — |
| — | Households — a household of one's own and one-use invite codes; each phone in one household, moved from Account; a household started from another shares its cookbook and keeps its own weeks, receipts, prices and currency (chosen once); a new meal lists who is here. Migration `0062`, with the sync config | `v0.43.0` | [0066](./active/0066-households.md) |
| — | A European receipt's date reads day-first — a slashed date whose numbers allow one reading takes it, a dotted one is day-first, any other follows the household's currency (month-first in USD and CAD); month names in six European languages. No migrations | `v0.43.1` | [0066](./active/0066-households.md) |
| — | Homes — one household, many homes: each home its own weeks, Shop, prices and currency, recipes and ingredients shared; homes on Account (add, invite, say which home you are in, other phones follow); each household's own Claude key, sealed on the server. Migration `0063` | `v0.44.0` | [0068](./active/0068-households-and-homes.md) |
| — | The welcome tour and what's new — a spotlight tour of Library, Week, Cook and Shop (and the home you are in, with two) once per phone; after an update, the newest release note as a sheet whose tour walks only its new things; Replay on Account. No migrations | `v0.44.0` | [0069](./active/0069-tour-and-whats-new.md) |
| — | Feast — several recipes on one Week meal become one plan for the day: Claude (Opus 5.5) breaks each recipe down and lays every job on the clock around the home's ovens, shelves and hob rings, asks only about clashes, and a pure-Dart checker refuses a plan that does not fit; cooked from a timeline (a lane per dish on a tablet, one column on a phone) with ticks, Nudge, a Now card and timers that start themselves. Migrations `0064`, `0065`, `0067`, `0068` | `v0.45.0` | [0070](./active/0070-feast.md) |
| — | Account redesign — each home a card with its week, money and kitchen; usual portions go up in quarters or as typed (migration `0066`); the Kitchen its own page | `v0.45.0` | [0071](./active/0071-account-redesign.md) |
| — | The 0.45 note — What's new names Feast, with three stops on doors every phone has | `v0.45.0` | [0069](./active/0069-tour-and-whats-new.md) |
| — | Feast plans on the server — the planning loop runs as steps in `feast-plan`, kicked by Postgres, so a locked phone loses nothing; every phone sees the same progress and question; a $5 cap per feast with *Allow another $5*; *Stop planning* (migration `0069`) | `v0.46.0` | [0070](./active/0070-feast.md) |
| — | Feast timers by push — every device of the home rings with Ansi closed (Firebase on Android, Web Push on the iPad), *+1 min* everywhere and *Stop*; the question and the plan pushed too (migration `0070`) | `v0.46.0` | [0070](./active/0070-feast.md) |
| — | Feast planning online — the phone starts, reads and answers a planning run through the server, never its synced copy, so a cold open from a push cannot start or replace a run; one going run per feast, enforced by the server; a connection strip while it can't reach Ansi; the feast form's save is checked by the server and a refusal shows on the form; Android asks for notifications after sign-in (migration `0071`) | `v0.47.0` | [0072](./active/0072-feast-planning-online.md) |
| — | The web app notices a new release — stamped with its release, it checks on returning to the front, every half hour and on a refused write, and reloads on its own at a safe moment (else a strip); script addresses carry the release so the reload runs the new code. No migrations | `v0.48.0` | [0073](./active/0073-web-new-release-reload.md) |
| — | Feast's oven questions asked whole — one question per stretch of the day, earliest first, each option a whole plan; an answer holds for the rest; every hot dish comes off the heat at serving, apart from its own rest; a moved dish's time is the cook's. No migrations | `v0.48.0` | [0074](./active/0074-feast-clash-questions.md) |
| — | Feast plans by patch — the whole plan written once, then each check sends only the jobs that move; options and the hand-in name a passed check, and an option whose plan has not passed is refused. No migrations | `v0.49.0` | [0074](./active/0074-feast-clash-questions.md) |
| — | One spinner — every spinner turns on its own centre | `v0.48.0` | [0073](./active/0073-web-new-release-reload.md) |
| — | A feast you can read — the plan opens on Steps in full with their amounts, an Ingredients list of what to get out, the lanes under Timeline. No migrations | `v0.50.0` | [0070](./active/0070-feast.md) |
| — | Feast timers and editing — put in and take out as two steps, with *It's in* starting the timer and *It's out* ending it on every device; a late start moves what follows; *Edit plan* reorders, changes, adds and removes steps, in place of *Nudge*; a step opens its recipe (migration `0072`) | `v0.51.0` | [0070](./active/0070-feast.md) |
| — | Every search field clears in one tap (phase 0) | `v0.51.0` | [0075](./active/0075-recipes-without-servings.md) |
| — | Recipes without servings (phases 1 and 2) — Serves is optional and scales in batches without it; + adds and ✕ clears Serves and each Makes amount; a cleared value something needs is asked about on Save (migration `0073`) | `v0.52.0` | [0075](./active/0075-recipes-without-servings.md) |

## Stretch

- **11 — Anti-waste extras.** Freezer batching, monotony warnings,
  package-size flags. Unscheduled.
