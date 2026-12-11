# Exec plan: the welcome tour, and what's new

- **Status:** draft (designed, not built)
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-11

## Goal

A person who joins sees a short spotlight tour of the four places that matter
(Week's add, the day's totals, Cook, Shop) and can skip it in one tap. After
an update that carries notes, a sheet says what is new, and its *Take the
tour* walks only those new things. Both run on one tour engine that points at
real widgets by name, not by screen position, on the phone and the wide
layout alike.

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
- [ ] **Replay**: one Account row, *Replay the welcome tour*.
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
3. **The welcome tour** (`features/tour/`). Four steps, their anchors on
   Week's *add a meal*, the day's totals line, and the Cook and Shop
   destinations (bottom nav on the phone, side nav on wide, same ids).
   Anchors go only on chrome and the first rows a screen builds, never deep
   in a lazy list. Add the Account row.
4. **What's new** (`features/tour/domain/release_notes.dart`, the sheet, the
   release tour), then the first real note, written for the release that
   ships this.
5. Smoke seeding plus the tour scenario. Board frames. Phone look.

Steps 1–2 land together. 3 and 4 depend on them, not on each other.

## Decision log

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
