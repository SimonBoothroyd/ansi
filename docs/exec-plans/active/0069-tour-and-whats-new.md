# Exec plan: the welcome tour, and what's new

- **Status:** draft (designed, not built)
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-11

## Goal

A person who joins sees a short spotlight tour of the places that matter
(Week's add, the day's totals, Cook, Shop, and the home they live in) and can
skip it in one tap. After
an update that carries notes, a sheet says what is new, and its *Take the
tour* walks only those new things. Both run on one tour engine that points at
real widgets by name, not by screen position, on the phone and the wide
layout alike.

The first note is **homes** ([plan 0068](./0068-households-and-homes.md),
ADR-0020). Everyone already on the app, Ana included, meets homes through
that note's tour, not the welcome tour.

## Acceptance criteria

- [ ] **Tour engine**: one overlay in `shared/` that dims the app, cuts a
      rounded hole round a named anchor, and shows a callout card (kicker,
      title, line, Skip, step dots, Next/Done). The hole glides between
      steps; with reduced motion it jumps. Built from Forui and our own
      widgets only.
- [ ] **Anchors**: `TourAnchor(id: 'week.add', child: …)` registers its
      element while mounted. A step names an anchor id and the route it lives
      on. The engine goes to the route, waits for the anchor (a short
      timeout), scrolls it into view, then measures it. No anchor in time →
      the card shows centred with no hole, and the tour goes on.
- [ ] **Guard**: a structure test fails when a tour or release note names an
      anchor id that no `TourAnchor` in `app/lib` carries, or when two
      `TourAnchor`s carry the same id.
- [ ] **Welcome tour** on the first shell this phone shows after a sign-in,
      once per phone. A phone that already had the app (a cached household)
      counts as having seen it, so existing users never get it on upgrade.
- [ ] **What's new**: release notes as a list in code, newest first, each
      with an id (its tag), a headline per bullet, a line, and an optional
      anchor plus route. On launch, the newest note this phone has not seen
      shows as a sheet, once. A phone that has just had the welcome tour marks
      every note seen. A release with no note shows nothing.
- [ ] **The release tour visits only the new things**: *Take the tour* runs
      one step per bullet that names an anchor, in the sheet's order. A
      bullet without one (Fixes) has no stop. The sheet marks each bullet
      that has a stop *on the tour*, and the button counts them. No bullet
      with an anchor → no button.
- [ ] **The homes note** is the first entry in the list, so every phone
      that already had the app shows it on its first launch of the release
      that ships this plan, whichever release homes itself shipped in. Its
      bullets and stops are in *The homes note* below.
- [ ] **The welcome tour's homes stop**: a newcomer who joined with a code
      ends the tour on Account's homes, told which one they live in.
- [ ] **Replay**: one Account row, *Replay the welcome tour*.
- [ ] **Every feature release decides on a tour.** Not every change needs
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
- [ ] Neither the tour nor the sheet opens over a sheet, a dialog, the
      connecting view or a deep-linked page; it waits for the shell to be
      idle. The system back gesture skips.
- [ ] Seen-state lives in `DevicePrefs` under one new prefix, `ansi.tour.`,
      and is **not** in `sweptOnSignOut`. Signing out must not replay the
      tour.
- [ ] Smoke: the integration harness seeds the seen keys, so existing
      scenarios never meet the overlay. One new scenario walks the welcome
      tour on a fresh install and skips a second run.
- [ ] Tests: the engine (step order, the missing-anchor fallback, skip,
      reduced motion), the note picker (newest unseen, fresh install marks
      all seen, no-anchor bullets drop out), the guard, and widget tests of
      the sheet and the Account row.
- [ ] Docs: this plan, the board (`navigation.html` for the overlay, the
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
3. **The welcome tour** (`features/tour/`). Five steps, their anchors on
   Week's *add a meal*, the day's totals line, the Cook and Shop
   destinations (bottom nav on the phone, side nav on wide, same ids), and
   Account's homes (`account.homes`).
   Anchors go only on chrome and the first rows a screen builds, never deep
   in a lazy list. Add the Account row.
4. **What's new** (`features/tour/domain/release_notes.dart`, the sheet, the
   release tour), then the homes note.
5. Smoke seeding plus the tour scenario. Board frames. Phone look.
6. The release rule: the `AGENTS.md` bullets, the `/ship` step, and the
   `docs-ready` check, with cases in `scripts/tests/ship_test.sh`.

Steps 1–2 land together. 3 and 4 depend on them, not on each other.

## The homes note

Draft. The owner writes the final words. Each bullet names its anchor. Ids
not in the welcome tour are new `TourAnchor`s on Account
(`households_section.dart`) and the Library header.

| Bullet | Stop (anchor · route) |
|---|---|
| **Your homes live on Account.** The 👥 in Library’s header opens it. | `library.account` · Library |
| **One household, more than one home.** Recipes and ingredients are shared. Each home keeps its own week, Shop, prices and currency. | `account.homes` · `/account` |
| **Moving is one tap.** Tap the home you're in, and every phone of yours follows without losing an edit. | `account.homes` · `/account` (the same hole, a second card) |
| **Invite someone, or add a home**, from the household's header. | `account.household` · `/account` |
| **Your household's own Claude key** pays for import, receipts and Ask. One member sets it. | none (it is already set for the owner's household) |

The note ships with homes' reader release (*Ship order*, below), so it names
only what that release can do. That is homes as rows with a tap to move, the
header's ⋯ (*Add a home*, *Invite someone*, *Start a new household*, *Join
another household*), and the Claude key. The writer release's first-sign-in
screen and *Delete a home* get their own note when they ship.

## Ship order

Homes' reader release is **held untagged until this plan is built**, and
both go out in one release. Ana meets homes and its tour on the same launch.
Homes' owner gates (the KEK, the deploy, the key switch) wait with it.
Order: build this plan, write the homes note's final words, then run homes'
reader gates and ship the two together.

## Decision log

- 2026-12-12 — **Renumbered from 0068**, which households-and-homes took on
  main first.
- 2026-12-12 — **Big or hidden features get a tour before they ship**
  (owner: *"not every little thing needs it, but big new (esp. more hidden
  UIs) feats should get them"*). The builder writes it, `/ship` asks the
  question, and `docs-ready` makes every minor release answer it.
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

- **Anchors on Account must survive both homes releases.** `account.homes`
  and `account.household` sit on the section's rows and header, which both
  releases keep. Re-read them against `households_section.dart` when
  building.
- **Account door (option F) not ruled.** This plan builds the smallest
  version: one *Replay the welcome tour* row, no release history, no way to
  reopen an old sheet. The owner may want more.
- **Copy is a draft.** The canvas wording for the four welcome steps and the
  sheet is a placeholder; the owner writes or approves every line before
  build, and `copy_rules_test` applies.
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
- [ ] `ARCHITECTURE.md`'s standing table matches reality for every area touched.
- [ ] `app/AGENTS.md` "Current focus" and command list still true.
- [ ] Feature steps: `make test-sim` run on a booted simulator (the UI paths CI
      can't reach), and the result recorded here.
- [ ] Tech-debt rows **added** for corners knowingly cut, and **retired** (or
      narrowed) for debt this step paid off.
- [ ] New migrations or seed changes? None planned.
- [ ] `make ci` green.
