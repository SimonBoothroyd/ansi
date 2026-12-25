# Architecture

> The top-level map of the system for humans and agents. Deeper detail lives in `docs/` (see `docs/README.md`); the *why* behind choices is in `docs/decisions/`.

This is the "why", cross-referenced to decision records (`docs/decisions/`). The
"what to build next" lives in `docs/exec-plans/roadmap.md`. Product behaviour lives
in `docs/product-specs/`.

## Stack (decided)

| Layer            | Choice                                   | ADR |
|------------------|------------------------------------------|-----|
| Client framework | Flutter 3.44+                            | 0002 |
| UI components    | Forui (shadcn-style, MIT)                | 0002 |
| State / DI       | Riverpod 3 (codegen) + go_router         | 0003 |
| Models           | Freezed + json_serializable              | 0003 |
| Backend          | Supabase (Postgres + Auth + Storage)     | 0002 |
| Offline sync     | PowerSync (local SQLite + upload queue)  | 0002 |
| Auth             | Google OAuth via Supabase Auth           | 0002 |
| Import extraction| Flash-tier multimodal LLM, server-side   | 0004 |

## The shape of the app

Feature-first + MVVM, which is the layout Flutter's own architecture guide
recommends. Each feature is a vertical slice:

```
lib/features/<feature>/
  domain/         # entities + repository interfaces — PURE DART, no Flutter
  data/           # repository implementations, DTOs, PowerSync queries
  presentation/   # Views (widgets) + ViewModels (Riverpod notifiers)
```

`lib/core/` holds cross-cutting code that never depends on a feature: the unit
system, config, router, theme, the PowerSync database, and the `Result` type.
`lib/shared/` holds reusable widgets.

**Dependency direction:** `presentation → domain ← data`. Views read state from
ViewModels; ViewModels call repository *interfaces* in `domain/`; `data/`
implements them. This is what makes ViewModels and domain logic testable by
overriding a repository provider with a fake — no widget tree, no network.

**Domain purity is enforced.** `core/units` and every `domain/` folder must not
import `package:flutter`. CI greps for violations (`.github/workflows/app.yml`).
It keeps the most important logic (unit conversion, batch clustering, list
aggregation) runnable as plain Dart tests.

## The sync model

One shared household dataset; both members full read/write; everything scoped to
`household_id`. PowerSync owns the write queue: the app reads and writes a local
SQLite database and syncs when online.

Auth gates the whole app (step 7): sign in (Google OAuth, or dev email/password
locally) → `ensure_onboarded` resolves or creates the household → an access-token
hook stamps `household_id` into the JWT → PowerSync `.connect()` scopes every
synced bucket to it ([ADR-0006](./docs/decisions/0006-sync-auth-and-onboarding.md)).
A person is in one household (a `family` row: its people and shared food,
synced by `cookbook_id`) and lives in one of its homes (a `household` row:
weeks, Shop, receipts, prices, currency), and joins another only by invite
code ([ADR-0020](./docs/decisions/0020-one-household-many-homes.md)). RLS
asks whether a row is in the caller's household, not whether it matches the
claim, so a write queued in one home lands after a move to another. Every
sign-in follows a move: it notices a token naming another home or its own
roster row (`here` today; `lives_in` once migration 0064 sends it), stops
syncing down, uploads its queue, then clears and re-syncs.
`core/sync/session.dart` drives this; the router holds the user on a
`/connecting` screen until the household is ready. Standing up real cloud
infra: [`docs/cloud-setup.md`](./docs/cloud-setup.md).

Conflict resolution (spec §3): independent rows (list contributions, recipes)
union on concurrent adds and never collide; field edits are last-write-wins
(fine for two trusted users); deletes are soft-delete tombstones. No CRDTs.

```
Flutter app  ──writes──▶  local SQLite  ──PowerSync queue──▶  Supabase Postgres
     ▲                        │                                     │
     └──────reactive reads────┘◀──────PowerSync sync stream─────────┘
```

## The one architectural spine: matching is online-only (ADR-0004)

Recipe import is the only place matching against a *reference set* happens,
and import is always online (we're either fetching a webpage or calling a
vision model). The phone's own search boxes do carry a typo tier, but it is a
deterministic scored comparison over the household's few hundred synced rows,
offered under a "did you mean" header for a human to pick, never a resolution — see
[`docs/design-docs/search-and-matching.md`](./docs/design-docs/search-and-matching.md). That single
fact means the phone never needs an embedding model or the 8,000-row USDA
reference set. The match engine lives entirely server-side (a Supabase edge
function); only human-readable, already-resolved `ingredient` rows sync to the
device.

Two lookups that look similar but are different jobs (design doc §10):

- **Machine proposes, then a human confirms** — import reconciliation. Online,
  full ranked cascade, auto-accepts above a threshold. Server-side.
- **Human picks from a list** — every search box on the phone (the ingredient
  picker, both recipe pickers, the Library). Offline, one three-tier rule
  (`searchRank`) over the synced rows. On-device.

The barcode add flow does not bend this: a barcode is a **primary
key**, so the Open Food Facts read is an exact-key fetch, not matching, and it
runs on the device (the API is keyless and free, and its rate limit is per IP —
a shared server address would pool every household onto one budget). What comes
back is a *draft*, never a row.

## Two-tier ingredient vocabulary (ADR-0005)

- `ingredient` — the household's lean, curated vocabulary (~150–300 rows). The
  match target, and the only ingredient data that syncs to devices.
- `usda_food` — the full USDA FoodData Central reference, read-only,
  server-side only. Used to *create* ingredients and to prefill stubs. Never
  matched against at import.

**Nothing matches an ingredient to USDA on its own.** Because `usda_food` never
reaches a device, the one door to it is `probe_usda`, a read-only `security
definer` RPC called when a person opens the USDA search on the flesh-out form.
It ranks with BM25 over four server-only index tables (migration `0029`),
writes nothing, and hands back candidates; the pick fills the form's **draft**,
and the draft lands with everything else in a single Save
([ADR-0011](./docs/decisions/0011-one-save-one-write.md)). A row stays
`status='stub'` until a human confirms it, because confirming is a human act.

That human works in `features/ingredients`, which owns the in-app **manager**
(`/ingredients`) and the flesh-out form at `/ingredients/:id` — the one place a
vocabulary row is created or edited: `allowed_units`, density, macros, name,
aliases. So the admission list ([ADR-0008](./docs/decisions/0008-unit-admission-model.md),
amended by [ADR-0009](./docs/decisions/0009-density-unlocks-both-families.md)) is
no longer write-once-at-creation. That list is also where `piece` lives or does
not, and what puts it there is a **number on the row**:
[ADR-0015](./docs/decisions/0015-piece-weight-is-a-row-fact.md) makes
`piece_basis_amount` — what one of the thing weighs — a row fact exactly as
`density_g_per_ml` is. A density unlocks the other mass/volume family; a piece
weight unlocks `piece`, and only on a row whose default unit is `piece`. A
`piece` default with no weight is a stranded default the form refuses to save,
so nothing downstream ever has to decide what a `piece` meant. Measures keep
the job they always had: the words for sizes, fragments and containers.

Matching against a couple hundred ingredients the household actually uses is
high-precision; matching against 8k SR Legacy rows is not.

Both tables (+ `ingredient_alias`) live in `supabase/migrations/0002`;
`ingredient_measure` (migrations `0009`/`0010`, step 7.6) rides with the
vocab: named per-ingredient measures with gram weights ("1 potato, medium =
213 g") — the honest count↔mass bridge for count foods
(`app/lib/core/units/measure.dart`), referenced by nullable `measure_id` FKs
on `recipe_line_item` and `shopping_list_contribution`, each row carrying its
weight's provenance (`source`, 0010). Its recipe-side counterpart is
`recipe_measure` (migration `0048`): a household word for one of what a
*recipe* makes — `blob`, `ladle`, `patty` — defined the same way, as an
`amount` in a `unit` (a blob is 15 g), so a component line can say `3 blob` of
a sauce and the recipe's own `makes` turns the 45 g into a share of a batch. It
carries its own unit rather than inheriting a basis, because a recipe has no
single one; it may only be coined while the recipe states a `makes` in the
unit's family; and it carries no provenance, because a recipe's words only ever
come from the household that wrote the recipe. The rows that fill the
ingredient measures come from the
checked-in seeds (`supabase/seed_vocab.sql` — the whole curated household
vocabulary in one generated file: ingredients with their densities, macros,
piece weights and explicit `allowed_units`, plus their aliases and measures;
`seed_usda.sql` + `seed_usda_index.sql` — the server-only USDA reference and
its search index), run in that order by `supabase db reset`. The vocabulary
is not derived from raw sources any more: `seed_vocab.sql` is generated from
`supabase/seed/snapshot.jsonl`, an export of the owner's live household, so
the direction is **cloud → seed** and the curated rows ARE the input
(`supabase/seed/README.md`).

## Data flow: plan → cook → shop

The whole product is one derivation pipeline (spec §4):

```
week_plan (what you want to eat)
   │  group by recipe, split by shelf life (greedy, O(n log n))
   ▼
batch cook plan (cook sessions: when to cook, at what scale)
   │  one contribution per (cook session, ingredient), scaled by the session
   ▼
shopping list (summed in canonical base, with per-source provenance)
```

The cook plan and shopping list are *derived views*, not hand-authored — the
core product thesis (see `docs/product-specs/product-spec.md` §4). Both are
computed at read time: there is **no** `cook_session` table, and the shopping
list's cook contributions are re-derived per device (steps 5–6). The only
persisted shopping state is the thin overlay — per-ingredient check-off,
manual/free-text contributions and the amount already at home
(`shopping_list_entry` / `shopping_list_contribution`, migrations `0006` and
`0058`; ADR-0007).

## Environments & secrets

Client config (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `POWERSYNC_URL`) is injected
at build time via `--dart-define` and read in `lib/core/config/env.dart`. Nothing
sensitive is committed. The extraction model key is a **server-side** secret set
on the edge function, never shipped to the client.

## Where each area stands

One row per area of the system, so a gap is visible without reading the code.
🟢 solid · 🟡 partial · 🔴 thin or missing. A 🟡 or 🔴 row names the gap that
holds it there; a 🟢 row names what holds it up. Detail lives behind the link —
this table stays one line per area.

| Area | Grade | The gap | Link |
|---|---|---|---|
| Unit system (`core/units`) | 🟢 | Conversions, named measures and the count↔basis bridge are pure Dart, and a missing density or a bad amount refuses instead of guessing; one number rule prints and parses a kitchen unit as a fraction and a scale unit as a decimal, held by a structural test that no surface formats its own. | [ADR-0008](./docs/decisions/0008-unit-admission-model.md) · [unit-and-measure-matching.md](./docs/design-docs/unit-and-measure-matching.md) |
| Ingredient data model + vocab | 🟢 | The seed is an export of the live curated household (cloud → seed), so seeded rows carry the measures, densities, piece weights and explicit `allowed_units` a person actually chose; one admission rule with a Dart mirror and shared vectors keeps SQL and app honest, and the generator lists every row that overrules it. | [ADR-0009](./docs/decisions/0009-density-unlocks-both-families.md) · [db-schema.md](./docs/generated/db-schema.md) |
| Ingredients manager (`features/ingredients`) | 🟢 | `/ingredients` and the flesh-out form own the vocabulary; the form writes once, on Save, in one transaction. Names and aliases share one namespace, and a row is retired only when nothing live names it — refused in the app and in the database. A price is an event kept as a receipt line, read back as a per-100 figure derived every time, never stored. | [README](./app/lib/features/ingredients/README.md) · [ADR-0011](./docs/decisions/0011-one-save-one-write.md) · [ADR-0017](./docs/decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) |
| Barcode add (`features/ingredients/barcode`) | 🟡 | No camera leg has run on physical hardware — a live scan, in-app capture and the camera-denied notice are one device errand — and nothing tests the live Open Food Facts API, so an upstream shape change would surface in a user's hands. | [tracker](./docs/exec-plans/tech-debt-tracker.md) |
| Recipes (`features/recipes`) | 🟢 | Editor, page, scaling and nested components run off one macro summation that reports `incomplete` rather than a wrong number; cost is its twin over the same walk, with an `at least` floor when a line is unpriced. Week mode stores changes as deltas over the base recipe; a component line is said in a unit or one of the target's own measures. A structural test keeps money and macros in separate records. | [README](./app/lib/features/recipes/README.md) · [product-spec.md](./docs/product-specs/product-spec.md) · [ADR-0017](./docs/decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) · [ADR-0018](./docs/decisions/0018-a-recipe-measure-is-a-named-amount.md) |
| Timers (`features/timers`) | 🟡 | A method's timer chip starts a timer at the middle of its range; timers are held by end time on the device (never synced), shown in a dock on every screen and the wide sidebar, and ring through a scheduled local notification with the phone asleep. Keep screen on sits in the recipe page's menu. The Android and iOS notification setup has not been compiled or run on a phone; the web build has. | [README](./app/lib/features/timers/README.md) · [plan 0050](./docs/exec-plans/active/0050-recipe-timers.md) |
| Ask Ansi (`features/ask`, `functions/ask`) | 🟡 | Questions about the recipe on screen, the week, the cook plan and the list, typed or spoken, from the recipe page and the four tabs: the `ask` function relays the conversation to Claude Haiku 5.5 and reads no table, and every tool runs on the phone over the app's own rows and Dart, so each amount and date is the app's. A change to the plan or the list is a card the member confirms; Confirm writes it in one transaction (`PlanningRepository.applyPlanChanges`) that refuses a meal edited meanwhile. The thread is the API's own turns kept append-only on the device. Unit, widget and keyless eval tests cover it; slice 1's paid eval passed, slice 2's has not been run, nothing of slice 2 has run on a phone, and each household spends its own Claude key, so its limit is the one it sets in the Anthropic console. | [README](./app/lib/features/ask/README.md) · [plan 0053](./docs/exec-plans/active/0053-ask-ansi.md) |
| Feast (`features/feast`, `functions/feast-plan`) | 🔴 | The domain: a plan's tasks on clock times, and the checker that holds a plan to the kitchen and the cooks (one oven temperature at a time, one task per pair of hands, waits and holds, dry prep before heat, everything on the day and done by serving), one sentence per broken rule, also run as a command (`app/tool/feast_check.dart`). Planning runs on the server, and the app talks to it directly (migration 0071): `feast_planning` reads a feast's plan and newest run, `feast_plan_start` starts one (only from a tap, once the device has caught up, idempotent per run id) and `feast_plan_reply` sends a cook's word, and `feast_save` is the feast form's save, validated and written there in one transaction; Realtime on `feast_run` rings the planning screen to read again, with a 20 s safety read and a connection strip when the server can't be reached; what has synced about a run only draws the Week row's badge and locks the feast form, and the database refuses a change to a feast being planned (`23514`, named by the sync banner). `feast-plan`, kicked by the database through `pg_net` on each committed step and by a `pg_cron` watchdog, takes one step at a time (a recipe's breakdown, the first turn, one turn of Claude Opus 5.5 at high on the household's key, or a cook's reply), stores each paid answer with its spend before acting on it, holds every plan to the app's own checker compiled to JS (`feast_domain.js`, kept fresh by CI), caps a feast at $5 until a cook allows more, and writes the plan to `feast_plan`. Each recipe's breakdown is cached in `feast_breakdown` (synced to every home of the household) under a sha-256 of the recipe as sent, the schema version and the model pin. A question shows on every phone of the home and the first answer is kept. The old `feast` relay stays deployed, unchanged, for v0.45.0 phones. A feast is a `feast` row and one meal per dish (`plan_entry.feast_id`); the Week draws it as one row with its form (*planning*, *a question*, *plan again*, *not planned*), and Account → this home holds the kitchen (`household.kitchen`). The plan's page is its timeline (a lane per dish on a tablet, one column on a phone); on the feast's day it leads with the kitchen's Now card, and what cooks is two steps, put in and take out: a tap says it is in (`feast_start`), which starts its timer, or out (`feast_tick`), and going in late slides what has not started only as far as it must (`feast_nudge`). *Edit plan* reorders, changes, adds and takes out steps, ahead or on the day, worked out on the device and kept beside the plan (`feast_edit`, migration 0072). Migration 0069 and `feast-plan` are not deployed. | [README](./app/lib/features/feast/README.md) · [feast-plan](./supabase/functions/feast-plan/README.md) · [plan 0070](./docs/exec-plans/active/0070-feast.md) |
| Push (`features/push`, `functions/feast-ring`, `_shared/push.ts`) | 🔴 | A feast's timers ring on every device of the home with Ansi closed: Postgres reads each timer's end from when it was started (`feast_start`), its extra minutes (*+1 min*, `feast_extension`) and ticks, and what is due to go in from the plan, its edits and its nudges in the kitchen's zone, and pg_cron (every ten seconds) has `feast-ring` send it through one sender, FCM HTTP v1 to Android and Web Push (VAPID) to a browser. Devices register in `push_device` (migration 0070), its token never readable by a client; *Ring on this phone* is a flag on the row. Built against fakes only: no real FCM or Web Push send, the Kotlin service and the browser worker never run on a device, migration 0070 not deployed, and the owner's Firebase project and keys not made (`docs/cloud-setup.md` §3e). *It's in*, *It's out* and *+1 min* on a notification each count on every device; *Ring on this tablet* sits under *Also ringing on* on a wide screen. | [README](./app/lib/features/push/README.md) · [plan 0070](./docs/exec-plans/active/0070-feast.md) |
| Release on the web (`features/release`) | 🟡 | The web build is stamped with its release (`version.json` and `ANSI_RELEASE`), and its script addresses carry it (`scripts/web_cache_bust.sh`). A tab asks for `version.json`, past every cache, when it comes back to the front, every 30 minutes in front and when a write is refused; on a different release it reloads to `?v=<release>` when it is back in front with nothing open, nothing saving and no timer ringing, and otherwise shows the herb strip *A new Ansi is ready* in the sync banner's place. A refused write's banner then says to reload. Off the web it does nothing. Tested with a fake host and binding; never yet run against the live host or on a phone. | [plan 0073](./docs/exec-plans/active/0073-web-new-release-reload.md) · [release.md §6.3](./docs/release.md#63-three-facts-about-the-build) |
| Share link (`features/share`) | 🟢 | Live on `getansi.app` from `v0.28.0`. The recipe page's ⋯ menu asks the server for a recipe's link (`share_recipe`, migration 0054 — the server mints the token and checks the recipe is this household's; a client cannot write a share row) and hands it to the share sheet, or copies it on the web; *Stop sharing* revokes it. Online only, never synced, and offered only by a build given `SHARE_BASE_URL` (release builds read the repository variable). The page is the app's own Dart compiled to one JS bundle (`features/share/page`, reading rows through the same `recipe_rows.dart` the repository does), rendered by the public `share-recipe` function behind the `ansi-share` Cloudflare Worker, which owns `getansi.app` as a custom domain (registered with Cloudflare). Checked on a phone; the ⋯ menu has widget tests but no simulator smoke yet. | [README](./app/lib/features/share/README.md) · [plan 0051](./docs/exec-plans/active/0051-recipe-share-link.md) · [cloud-setup §3d](./docs/cloud-setup.md) |
| Books (`features/books`) | 🟢 | Library v3's header, row creation and refused delete, with a recipe row that carries serves and honest per-serving macros — or serves alone when the numbers are not honest. A book has a page of its own, `/books/:id`, drawn from the card's widgets; on a wide window the Library is an open ledger in one lazy list. | [plan 0028](./docs/exec-plans/completed/0028-library-v3.md) · [plan 0047](./docs/exec-plans/completed/0047-wide-screens.md) |
| Navigation (`shared/ansi_tab_shell.dart`, `core/router`) | 🟢 | One `StatefulShellRoute` under one bar, wrapped with every pushed route in one outer `ShellRoute`, so the chrome stands beside the content without moving a back rule — held row by row against the real route shape, beside the structural tests for the no-footer, no-bare-modal and guarded-push rules. On the web the URL is the route. Android's predictive back is verified only in a simulated binding. | [navigation.md](./docs/design-docs/navigation.md) |
| Tour and what's new (`features/tour`, `shared/ansi_tour.dart`) | 🟡 | One overlay above both shells cuts its hole round a `TourAnchor` named by id, so a stop is the real control on the phone and the desk; a missing anchor centres the card rather than failing, a structural test holds that every stop's anchor exists, once, and in debug the registry reports two mounted with one id. The welcome tour and the release notes are words in the domain; `ship.sh docs-ready` makes every minor release decide on a note. Gap: not yet seen on a phone or a desk, and the sim file that walks it has not run. | [README](./app/lib/features/tour/README.md) · [plan 0069](./docs/exec-plans/active/0069-tour-and-whats-new.md) |
| Wide screens (`shared/ansi_layout.dart`) | 🟢 | One file reads the viewport and one wrapper applies the 640 measure, held by a structural test that fails on a `MediaQuery.sizeOf`, a `.size` or a `LayoutBuilder` anywhere else under `lib/`. From `lg` up a rail or sidebar replaces the bar and `showAnsiSheet` presents as a dialog; each view that earns the width takes it through one `fullWidth` flag. The phone's 44 px target is not applied to pointer controls, and mouse drag-to-scroll stays off by choice. | [wide-screen.md](./docs/design-docs/wide-screen.md) |
| Sync layer (`core/sync`) | 🟢 | Onboarding, the household JWT claim and the queue drain are pinned by pgTAP and real-`ps_crud` tests; the offline-queue drain and a two-client session remain untested. | [ADR-0006](./docs/decisions/0006-sync-auth-and-onboarding.md) · [cloud-setup.md](./docs/cloud-setup.md) |
| Planning (`features/planning`) | 🟢 | The viewed week drives Cook and Shop; demand is fractional, from each member's `portion_factor`. A slot takes a recipe, a bare ingredient or a meal eaten out — exactly one, enforced by a server check — and a recipe can be varied for one week. The week's foot states what the plan costs (`at least …` when a meal is unpriced) and what the week's receipts came to, never reconciled. The picker leads with *Leftovers*, judged on the meal's day: the fridge rows good then and the freezer rows (a fridge row of a dish that freezes as `freeze by Mon`), soonest to go off first, and a pot not cooked yet (`cooks Sat`, from a cooking nobody ticked or an earlier week's meals no cooking holds yet), then the recipes that would use the most of last week's spare fresh food, scored by what the amounts they use cost; a dish with a pot to eat from asks *From leftovers · Cook fresh*, neither picked. A meal planned from a leftover links to its cooking (`plan_entry.cooking`) and is not cooked, bought or costed again; from a pot not cooked yet it adds to what that cooking makes, bought once in its week; and its Week row says `leftover` in its shelf's colour (a snowflake on the freezer's blue), warning `not enough left` or `past its date` without ever editing the plan; before its day its sheet offers *Cook fresh instead*. Spare food is weighed from the derived list and the receipt packs, never stored. | [README](./app/lib/features/planning/README.md) · [product-spec.md](./docs/product-specs/product-spec.md) · [ADR-0017](./docs/decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) |
| Cook-plan (`features/cook_plan`) | 🟢 | The plan is derived at read time — shelf-life clustering, freezer merge and batch-denominated component sessions over the week's own graph — so there is no `cook_session` table to fall out of date; the cook day is still display-only. Each pot is a remembered `cooking` with a fixed id, born at its first tick or pick; meals link to it, what it made is fixed at the first tick, and it is bought once in its earliest meal's week, so no read walks over weeks. A batch is cooked on the earliest day anybody ticked it, and good till that day plus its fridge life; a meal of another week shares a cooking only when picked from it. Cook asks nothing: a cooked batch's card says `✓ Cooked Fri` and what it left in one line, opening Leftovers. Leftovers (`/leftovers`, behind a fridge in the Week header) is the household's fridge and freezer, every cooking read in one flat query and one pure seam, put right on the page by `cooking_change` rows (an `N left` chip's stepper, whose count every later tick or untick still moves, Freeze, Froze it and Remove gone off, each with an Undo, *Add a leftover*); nothing clears itself, and a removal is final. Next week's Cook lists a meal eaten from an earlier cooking as one line. The old `leftover` tables are read-only until a later release drops them. A wide window draws the same plan as one schedule sheet off the same words and keep-window geometry as the phone's card. | [tracker](./docs/exec-plans/tech-debt-tracker.md) |
| Shopping (`features/shopping`) | 🟢 | The list is derived per device over a thin persisted overlay, sums only within a family unless a density bridges it, and shows bad data rather than dropping it. A row is counted and bought in the measure it was asked for, leads with the whole amount bought over its need, opens where it came from from its amount, and reads by aisle; the basket, *At home* and the plan's notes fold to one line each. A row is priced at the cheapest seen on a receipt in 90 days, with its store, and the trip's estimate sums the same figures (`at least …` when a row has no price); adding starts from one search field at the top, the receipts icon in the header leads to the ledger that scans, and a toggle opens a pass for saying what is already at home, taken off the need honestly or not at all. | [README](./app/lib/features/shopping/README.md) · [ADR-0007](./docs/decisions/0007-shopping-list-thin-overlay.md) · [ADR-0017](./docs/decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) |
| Import pipeline, server (`supabase/functions`) | 🟢 | One forced LLM path into a deterministic, household-scoped cascade, answering as an event stream that names each stage; tested end to end without network or keys against blessed gold labels. `import-receipt` reads a receipt through the same spine: it writes nothing (a spying executor asserts every statement is a select) and recalls the household's own past answers per printed name ([§12.4.1](./docs/product-specs/import-and-matching.md#1241-what-the-household-itself-remembers)). | [import-and-matching.md](./docs/product-specs/import-and-matching.md) · [ADR-0004](./docs/decisions/0004-matching-is-online-only.md) |
| Import client (`features/import`) | 🟢 | One merged, always-editable review screen — sections renamed, added and deleted without losing a line, lines minted and dragged — over pure-Dart resolution and validation, with the commit pinned against the server's golden fixture. The reading screen is a checklist the server fills in over its event stream, never a timed guess. A wide window is three columns: the source, the lines, and one line's form. No camera leg has run on real hardware. | [README](./app/lib/features/import/README.md) · [import-and-matching.md](./docs/product-specs/import-and-matching.md) |
| Receipts (`features/receipts`) | 🟢 | A photographed receipt reads through the import pipeline and is confirmed line by line; the lines' sum is held against the printed totals as a flag, never a refusal. No alias is learned; the household's own pack and match carry over under the printed name. Save is one transaction, and a saved receipt reopens on the same review. The desk's three-column review is drawn and unbuilt. | [README](./app/lib/features/receipts/README.md) · [ADR-0017](./docs/decisions/0017-a-cost-is-a-unit-price-never-an-allocation.md) |
| Evals (`evals/`) | 🟡 | The matching half runs in CI, but the extraction half needs real provider keys and a local photo corpus — the corpus, its gold and every saved run are local-only because they are cookbook pages — so the half that chose the provider is unprotected in CI and there is no trend line outside the owner's machine. | [evals/AGENTS.md](./evals/AGENTS.md) |
| Account and the Claude key (`features/account`, `shared/claude_how_to.dart`) | 🟡 | Account shows the one household, its homes as rows (a tap moves you through `SessionController.switchHousehold`) and its acts behind the header's `⋯`; Start and Join carry the ordinary leave confirm. Account → Claude is a write-only paste field over `set-claude-key` and the synced `family` status; the four Claude doors open one shared how-to sheet when the household has no key, and say the functions' key codes in one set of words. Widget and repository tests cover it. The server half (`set-claude-key`, the sealed key, the `no_key` doors, Start and Join over PostgREST, `family` over a local PowerSync) has run end to end on an isolated stack; the app has not run against it or on a phone. Start and Join are one server call each (`start_new_household`, `join_other_household`), which leaves the old household in the same transaction. Until the writer release a person keeps a member row per home, so moving into a home with no row of theirs is refused. | [households-and-homes](./docs/design-docs/households-and-homes.md) · [ADR-0020](./docs/decisions/0020-one-household-many-homes.md) |
| Errors & sync health (cross-cutting) | 🟢 | Every UI write goes through one door held by a structural test, one error state carries a mapped reason, and one sync-health provider feeds three readouts that cannot disagree — the shell's banner, `/account` and the Shop list's line. | [errors-and-sync-health.md](./docs/design-docs/errors-and-sync-health.md) |
| Docs / harness | 🟢 | `make docs-check` holds required files, link resolution, stream drift, table integrity, the ADR index and the freshness of the generated schema, so a skipped `make docs` is caught rather than noticed. | [docs/README.md](./docs/README.md) |
| CI (`.github/workflows`) | 🟢 | Seven workflows cover the app, backend, docs, evals, release, the Supabase deploy and the simulator smoke; a tag builds the browser bundle beside the phones and attaches it, with the Pages deploy a separate job gated on a host existing. The release builds one arm64 AAB and cuts the sideload APK from it with bundletool. The simulator smoke stays the local gate before landing; `sim` runs it on demand on an Android emulator, one runner per file, against the local stack in Docker. | [release.md](./docs/release.md) |

**The bar for "done" on any slice:** logic lives in the right layer (domain is
pure Dart) · tests cover it and would fail if it broke · a behaviour change
updates the doc that describes it · `make ci` and `make docs-check` are green.
