# Feature: tour

**Plan:** [0069 — the welcome tour, and what's new](../../../../docs/exec-plans/active/0069-tour-and-whats-new.md).
**Board:** [`navigation.html`](../../../../docs/product-specs/board/navigation.html)
(the overlay, the sheet, the release tour) · [`account.html`](../../../../docs/product-specs/board/account.html)
(the replay row).

A person who joins gets a short spotlight tour of the places that matter. After
an update that carries a note, a sheet says what is new, and its *Take the
tour* walks only those new things. Both run on one engine in `shared/` that
points at real widgets by name, on the phone and the wide layout alike.
Nothing here is synced: what a phone has seen is that phone's.

## Layout

```
shared/
  tour_anchor.dart      TourAnchor(id:) · the registry (keepAlive) · kNavAnchorIds
  ansi_tour.dart        AnsiTour (the run) · AnsiTourOverlay (dim, hole, card)
tour/
  domain/         PURE DART — the words live here, under copy_rules_test
    tour.dart             TourCard · welcomeTour · TourSeen · launchFor
    release_notes.dart    ReleaseNote · NoteBullet · releaseNotes (newest
                          first) · noteToShow · seenByShowing
  data/
    tour_seen_store.dart  TourSeenStore (SharedPreferences, `ansi.tour.`) ·
                          settleUpgradedPhone
  presentation/
    tour_steps.dart       cards → AnsiTourSteps · welcomeSteps · replay
    tour_launcher.dart    TourLauncher: the one launch-time decision
    whats_new_sheet.dart  the sheet and its Take the tour
    replay_tour_row.dart  Account's *Replay the welcome tour*
```

The router's outer `ShellRoute` builds `AnsiTourOverlay(TourLauncher(
AnsiWideShell(…)))`, so the dim covers the sidebar as well as the page.

## The engine

- A step names an anchor id and the location it lives on. The overlay goes
  there (a tab root is gone to, anything else pushed), waits up to 1.5 s for
  the anchor, scrolls it into view and measures it after every frame, so the
  hole follows a page that slides in. No anchor in time: the card is centred
  with nothing cut out, and the tour goes on.
- The hole is a `CustomPainter` with an even-odd path. It glides between
  steps; with reduced motion it jumps. Every tap lands on the dim, the hole
  included: the tour points at a control and never works it. Back skips.

## Anchors

| Id | Carried by |
|---|---|
| `nav.library` · `nav.week` · `nav.cook` · `nav.shop` | the bottom bar and the side nav (`kNavAnchorIds`) |
| `week.add` | `AddMealLine(anchor: true)`: on the phone Week, today's card (the first day's in another week); on wide, the day pane's add door |
| `week.feast` | the same `AddMealLine(anchor: true)`'s *new feast*, alone, inside `week.add`: on every phone, feast or none |
| `library.account` | the Library header's Account door (phone only: on wide the sidebar carries Account) |
| `account.homes` | the home cards of Account's household section, in every state |
| `account.kitchen` | `HomeKitchenRow`, the open home card's *Kitchen* row, in every state (offline too) |

Anchors go on chrome and the first rows a screen builds, never deep in a lazy
list. `test/structure/tour_anchors_exist_test.dart` fails when a tour names an
id no `TourAnchor` carries, or when two carry one id in source. An anchor drawn
more than once (one per card in a list) is a single `TourAnchor` that only one
instance turns on, as `AddMealLine`'s `anchor` flag does: in debug the registry
reports two anchors mounted with one id once a frame settles, which fails the
widget test that drew them.

## What a launch shows

One thing at most, once the shell is idle: a tab root on screen, nothing
pushed, no sheet or dialog, no tour running. So it never opens over a sheet,
the connecting view or a deep-linked page.

1. The **welcome tour**, until this phone has had it. The first card asks
   (*Not now* / *Show me*); the stops are Library, Week's add, Cook and Shop,
   and *You're in {home}* on Account when the household has two homes or
   more. Finished, skipped or declined, it records the welcome and
   every note as seen.
2. Else the **newest release note** this phone has not seen, as a sheet. It is
   recorded seen as it opens, with every older note.

Seen-state lives under `ansi.tour.` (`DevicePrefs.tourPrefix`), which sign-out
does not sweep. A phone with a cached household and no tour key had the app
before tours existed: `bootstrap.dart` runs `settleUpgradedPhone` before the
session starts and counts its welcome as had, so it meets the release note
instead.

The simulator harness marks everything seen on every launch
(`integration_test/support/stack.dart`); `integration_test/tour_test.dart` is
the one file that meets the overlay.

## Writing a release note

Every feature release decides. A new screen, a new door, or something that
moves or hides what people already use (behind a `⋯`, a long-press, a header
icon, Account) gets a note; a fix does not.

1. Wrap the control in `TourAnchor(id: 'area.thing', child: …)`. One literal
   id, at the widget.
2. Add a `ReleaseNote` at the **top** of `releaseNotes`, its id the tag it
   ships in (`vX.Y.0`). One bullet per change: a title (no full stop), a
   line, a mark, and the anchor plus its route for each bullet the tour should
   stop at. `{users}` in a line draws the users glyph inline.
3. The words go through the copy rules and the owner before they ship.

A minor release with no note writes `no tour` in its `docs/release.md` §3d row;
`scripts/ship.sh docs-ready` fails it otherwise, and the `/ship` skill asks
first.
