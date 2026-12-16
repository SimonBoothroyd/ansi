# Exec plan: the welcome tour, and what's new

- **Status:** shipped as `v0.44.0`; the 0.45 note (Feast) ships as `v0.45.0`
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-11

## Goal

A person who joins sees a short spotlight tour of the places that matter
(Library, Week, Cook, Shop, and the home they are in)
and can skip it in one tap. After
an update that carries notes, a sheet says what is new, and its *Take the
tour* walks only those new things. Both run on one tour engine that points at
real widgets by name, not by screen position, on the phone and the wide
layout alike.

The first note is **homes** ([plan 0068](./0068-households-and-homes.md),
ADR-0020). Everyone already on the app, Ana included, meets homes through
that note's tour, not the welcome tour.

## Acceptance criteria

- [x] **Tour engine**: one overlay in `shared/` that dims the app, cuts a
      rounded hole round a named anchor, and shows a callout card (kicker,
      title, line, Skip, step dots, Next/Done). The hole glides between
      steps; with reduced motion it jumps. Built from Forui and our own
      widgets only.
- [x] **Anchors**: `TourAnchor(id: 'week.add', child: …)` registers its
      element while mounted. A step names an anchor id and the route it lives
      on. The engine goes to the route, waits for the anchor (a short
      timeout), scrolls it into view, then measures it. No anchor in time →
      the card shows centred with no hole, and the tour goes on.
- [x] **Guard**: a structure test fails when a tour or release note names an
      anchor id that no `TourAnchor` in `app/lib` carries, or when two
      `TourAnchor`s carry the same id.
- [x] **Welcome tour** on the first shell this phone shows after a sign-in,
      once per phone. A phone that already had the app (a cached household)
      counts as having seen it, so existing users never get it on upgrade.
- [x] **What's new**: release notes as a list in code, newest first, each
      with an id (its tag), a headline per bullet, a line, and an optional
      anchor plus route. On launch, the newest note this phone has not seen
      shows as a sheet, once. A phone that has just had the welcome tour marks
      every note seen. A release with no note shows nothing.
- [x] **The release tour visits only the new things**: *Take the tour* runs
      one step per bullet that names an anchor, in the sheet's order. A
      bullet without one (Fixes) has no stop. The sheet marks each bullet
      that has a stop *on the tour*, and the button counts them. No bullet
      with an anchor → no button.
- [x] **The homes note** is the first entry in the list, so every phone
      that already had the app shows it on its first launch of the release
      that ships this plan, whichever release homes itself shipped in. Its
      bullets and stops are in *The homes note* below.
- [x] **The welcome tour** is the five stops in *The welcome tour* below.
      The homes stop shows only when the household has more than one home,
      so the count is four or five, and the cards say which.
- [x] **Replay**: one Account row, *Replay the welcome tour*.
- [x] **Every feature release decides on a tour.** Not every change needs
      one. A new screen, a new door, or something that moves or hides what
      people already use (behind a ⋯, a long-press, a header icon, Account)
      gets a release-note entry with stops. Three places hold this:
  - `AGENTS.md` and `app/AGENTS.md`: the lane that builds such a feature
      adds its `TourAnchor`s and its note entry in the same change, so the
      tour is written while the feature is fresh.
  - The `/ship` skill, step 1: read the release's `feat` commits and ask the
      question. If one qualifies and has no note, stop and say so before
      dispatching.
  - `scripts/ship.sh docs-ready`: a minor release (any `feat`) fails unless
      `release_notes.dart` has an entry for its version or its `release.md`
      §3d row says `no tour`. Every feature release then answers on purpose,
      and patch releases are never asked.
- [x] Neither the tour nor the sheet opens over a sheet, a dialog, the
      connecting view or a deep-linked page; it waits for the shell to be
      idle. The system back gesture skips.
- [x] Seen-state lives in `DevicePrefs` under one new prefix, `ansi.tour.`,
      and is **not** in `sweptOnSignOut`. Signing out must not replay the
      tour.
- [ ] Smoke: the integration harness seeds the seen keys, so existing
      scenarios never meet the overlay. One new scenario walks the welcome
      tour on a fresh install and skips a second run. *(Written:
      `SmokeStack.pumpApp(tour:)` and `integration_test/tour_test.dart`; not
      yet run on a simulator or the `sim` workflow.)*
- [x] Tests: the engine (step order, the missing-anchor fallback, skip,
      reduced motion), the note picker (newest unseen, fresh install marks
      all seen, no-anchor bullets drop out), the guard, and widget tests of
      the sheet and the Account row.
- [x] Docs: this plan, the board (`navigation.html` for the overlay, the
      sheet and the release tour; `account.html` for the row), a
      `features/tour/README.md`, `ARCHITECTURE.md`'s standing table.

## Approach

1. **Engine and anchors** (`shared/ansi_tour.dart`, `shared/tour_anchor.dart`).
   The registry is a keepAlive provider (`Map<String, BuildContext>`).
   `TourAnchor` adds itself in `didChangeDependencies` and removes itself in
   `dispose`. The overlay sits above both shells (`ansi_tab_shell.dart`,
   `ansi_wide_shell.dart`) so the barrier covers the whole window. The hole is
   painted (a `CustomPainter` with an even-odd path), not built from
   `Expanded` rows.
2. **The guard** (`test/structure/tour_anchors_exist_test.dart`). It scans
   `app/lib` for `TourAnchor(id: '…')` and the tour and note definitions for
   the ids they name.
3. **The welcome tour** (`features/tour/`). The stops and their anchors
   are in *The welcome tour* below. A destination's id is the same on the
   bottom nav and the side nav.
   Anchors go only on chrome and the first rows a screen builds, never deep
   in a lazy list. Add the Account row.
4. **What's new** (`features/tour/domain/release_notes.dart`, the sheet, the
   release tour), then the homes note.
5. Smoke seeding plus the tour scenario. Board frames. Phone look.
6. The release rule: the `AGENTS.md` bullets, the `/ship` step, and the
   `docs-ready` check, with cases in `scripts/tests/ship_test.sh`.

Steps 1–2 land together. 3 and 4 depend on them, not on each other.

## The welcome tour

Approved by the owner, after a fact review against `app/lib` and a copy
edit against the 0057 rules. Each card is a kicker, a title and
a line. Titles take no full stop. `{n}` is four or five; `{home}` is the home
the person is in.

| Stop | Anchor · route | Kicker · title · line |
|---|---|---|
| 0 | none (centred) | *Welcome to Ansi* · **A quick look round?** · {n} stops. Replay any time from Account. · buttons *Not now* / *Show me* |
| 1 | `nav.library` · `/` | *1 of {n} · Library* · **Your recipes** · Write one, or import one from a link or a photo. |
| 2 | `week.add` · Week | *2 of {n} · Week* · **Put a meal on a day** · A recipe, a food or a meal out, and who's eating. Each day adds up its kcal. |
| 3 | `nav.cook` · Cook | *3 of {n} · Cook* · **What to cook, and how much** · One batch per dish, sized for every meal it feeds. |
| 4 | `nav.shop` · Shop | *4 of {n} · Shop* · **One list for the week** · Everything the week's meals need, by aisle. Mark what you have in At home? |
| 5 | `account.homes` · `/account` | *5 of 5 · Account* · **You're in {home}** · Each home has its own weeks and Shop. Recipes are shared. |

Stop 2's hole is today's add line when today is in the week on screen, else
the first day's; on wide it is the day pane's add door.

## The homes note

Approved, under the same review. Kicker *New in 0.44*; sheet title **Homes**.
Ids not in the welcome tour are new `TourAnchor`s on the Library header and
Account (`households_section.dart`).

| Bullet (title · line) | Stop (anchor · route) |
|---|---|
| **Homes are on Account** · Open it from the [users icon] at the top of Library. Add a home or invite someone there. | `library.account` · Library |
| **One household, more than one home** · Recipes and ingredients are shared. Each home keeps its own week, Shop, prices and currency. | `account.homes` · `/account` |
| **Say which home you're in** · Pick it on Account. Your other phones follow. | `account.homes` · `/account` (the same hole, a second card) |
| **One Claude key per household** · It pays for import, receipts and Ask Ansi. One member sets it on Account. | none |

Buttons: *Take the tour · 3 stops* / *Got it*. The icon in the first line is
the Lucide `users` glyph drawn inline, never an emoji.

The note ships with homes' reader release (*Ship order*, below), so it names
only what that release can do. That is homes as rows with a tap to move, the
header's ⋯ (*Add a home*, *Invite someone*, *Start a new household*, *Join
another household*), and the Claude key. The writer release's first-sign-in
screen and *Delete a home* get their own note when they ship.

## The Feast note (0.45)

Signed off by the owner on the board (`navigation.html`, *What's new in
0.45*) and built. Kicker *New in 0.45*; sheet title **Feast**. It ships with
Feast ([plan 0070](./0070-feast.md)) and the Account redesign
([plan 0071](./0071-account-redesign.md)).

| Bullet (title · line) | Mark | Stop (anchor · route) |
|---|---|---|
| **Make a feast** · Start one from ‘new feast’ on any day. Add the dishes, when you eat and how many are cooking. | `utensils` | `week.feast` · `/week` |
| **Claude works out the timings** · Prep first, then every step on the clock. It only asks about clashes, like one oven wanted at two temperatures. | `sparkles` | none |
| **Cook from the plan** · Once it’s planned, its name on the Week opens the plan. Tick off each job as you go. The card at the top says what’s next. | `listChecks` | `week.feast` · `/week` (the same hole, a second card) |
| **Your kitchen is on Account** · Ovens, shelves and hob rings, set once for each home. Claude plans around them. | `chefHat` | `account.kitchen` · `/account` |
| **A card for each home** · Yours opens with its week, money and kitchen. Usual portions go up in quarters, or type your own. | `house` | none |

Buttons: *Take the tour · 3 stops* / *Got it*.

- **The tour points only at what every phone draws.** A plan's page is
  `/feasts/<id>`, which a note cannot name, and the tour never opens the
  form (a sheet). So no stop waits on a feast being planned.
- **Two anchors.** `week.feast` wraps the *new feast* tap inside
  `AddMealLine`, under the `anchor` flag that already picks the one
  `week.add` (today's card, or the first day's; the wide day pane's).
  `account.kitchen` wraps `HomeKitchenRow`, which the open home card draws
  in every state, offline too. Both nest inside an existing anchor.
- **The welcome tour's Week stop names it too.** Its line reads *A recipe,
  a food or a meal out, and who’s eating. Each day adds up its kcal. For a
  big meal, there’s ‘new feast’.* The hole, `week.add`, already holds the
  door.
- *Cook from the plan* leans on slice 7 (ticks and the Now card). If Nudge
  ships with a control of its own, it may want a sentence once it is drawn.

## Ship order

Homes' reader release is **held untagged until this plan is built**, and
both go out in one release. Ana meets homes and its tour on the same launch.
Homes' owner gates (the KEK, the deploy, the key switch) wait with it.
Order: build this plan, write the homes note's final words, then run homes'
reader gates and ship the two together.

## Decision log

- 2026-12-16 — **The Feast note is signed off as drawn, with one change**
  (owner, on the board's *Open on the board · the 0.45 note*). The plan's
  stop is a second card on the *new feast* hole; Account and Claude's
  timings are sheet bullets with no stop; and the welcome tour's Week stop
  names *new feast* too, which the drawing had left alone. A fresh editor
  then read every string; the owner took four of its changes: stop 2 says
  *Once it’s planned, its name on the Week opens the plan* (its hole is the
  *new feast* door, so the old line pointed at the wrong button), *Your
  kitchen is on Account*, *A card for each home* without the kitchen twice,
  and *It only asks about clashes*.
- 2026-12-12 — **The At home? stop folds into Shop's line** (owner:
  *"'Count what's in the cupboard' is so unclear, esp in the initial tour
  where no tabs show up"*). A fresh editor drafted the options, and the owner
  picked the fold: stop 4 ends *Mark what you have in At home?*, and the
  welcome tour is four stops, or five with two homes or more. `shop.at_home`
  is no longer an anchor.
- 2026-12-12 — **Built.** Three calls the tables left open: *Replay the
  welcome tour* starts at stop 1, without the card that asks (the person
  just said yes); a phone that skipped releases is shown only the newest
  note, and showing it marks every older one seen; on wide the Library
  header's Account door is not drawn, so the release tour's first stop shows
  centred there (the sidebar's Account door could carry it, under another
  id, if the desk look wants a hole).

- 2026-12-12 — **Renumbered from 0068**, which households-and-homes took on
  main first.
- 2026-12-12 — **Big or hidden features get a tour before they ship**
  (owner: *"not every little thing needs it, but big new (esp. more hidden
  UIs) feats should get them"*). The builder writes it, `/ship` asks the
  question, and `docs-ready` makes every minor release answer it.
- 2026-12-12 — **The copy is approved** (owner), as the two tables stand.
- 2026-12-12 — **Six welcome stops, At home? among them** (since folded
  into Shop's line, above; owner asked for
  an At home vs To buy explainer; a copy edit kept it its own stop, since
  it's the one thing a newcomer won't find alone). A fact review replaced the
  first draft's Cook, timer and homes claims, which were false, and added
  Library. The homes stop shows only with two homes or more.
- 2026-12-12 — **Prose goes through a fresh editor** (owner: no copy that
  *"sounds like agentic slop"*). Every tour and note string is read by an
  agent with no context against the 0057 rules and the app's printed words
  before the owner sees it.
- 2026-12-12 — **Homes waits for the tour** (owner: *"Wait for the
  tour"*). The reader release is held untagged on main and ships with this
  plan, so Ana gets homes and its tour together.
- 2026-12-12 — **Homes is the first note** (owner: wants it in the tour *"so
  ana knows how to use it right away"*). Ana already has the app, so homes
  reaches her as what's new. The welcome tour gains a homes stop for
  people who join later.
- 2026-12-11 — **Spotlight on first join** (owner chose option A of six
  drawn: spotlight, card deck, inline tips; sheet, quiet band, Account door).
  It points at the real control instead of describing it.
- 2026-12-11 — **What's new is a sheet on launch** (option D, owner). It
  interrupts once per release that has notes.
- 2026-12-11 — **Take the tour shows only what is new** (owner: *"take the
  tour is JUST A TOUR OF THE NEW THINGS!"*). A release's note is its tour: the
  bullets that name an anchor are the steps. There is no second list to keep
  in step.
- 2026-12-11 — **Anchors by name, not positions** (owner asked for something
  smarter than hard-coded locations, like the integration tests' finders).
  A widget announces itself; nothing searches the tree. The same id on the
  phone and the wide layout keeps the feature off a mobile-only fence, and a
  missing anchor degrades to a centred card instead of failing.
- 2026-12-11 — **Per phone, not per person**, so it needs no migration. A
  second phone shows the welcome tour once more, and it is skippable.

## Notes / open questions

- **Anchors on Account survive both homes releases.** `account.homes` wraps
  the household section's rows in every state (finding, offline, the
  homes), which both releases keep.
- **Account door (option F) not ruled.** This plan builds the smallest
  version: one *Replay the welcome tour* row, no release history, no way to
  reopen an old sheet. The owner may want more.
- **The copy is approved** (the two tables above). A build that needs a
  string changed puts it to the owner and through a fresh editor first.
  `copy_rules_test` covers `features/tour/domain` once it exists.
- **Per person instead of per phone** would mean a `member` column, a
  migration and a sync-rules change. Only if a second phone replaying the
  tour annoys.
- **Wide**: the side nav's Cook and Shop carry the same ids, so the four
  steps work there too. It still needs a desk look before the release.

## Step-done checklist

The code landing is not the step landing. Tick these before setting Status to
done and moving this file to `completed/`.

- [ ] Roadmap row updated: status flipped, one line on what shipped and what was
      deliberately deferred.
- [x] `ARCHITECTURE.md`'s standing table matches reality for every area touched.
- [x] `app/AGENTS.md` "Current focus" and command list still true.
- [x] Feature steps: the simulator gate (`sim.yml`), all thirteen files green
      on `cd2c50c9`, `tour` among them (run 49046053186).
- [ ] Tech-debt rows **added** for corners knowingly cut, and **retired** (or
      narrowed) for debt this step paid off.
- [x] New migrations or seed changes? None.
- [x] `make ci` green.
