# Exec plan: Account, redesigned

- **Status:** built, not yet shipped; not yet seen on a phone or a desk. The
  simulator smokes (`feast_test`, `week_test`) are updated but not run
- **Owner:** agent
- **Roadmap step:** — (owner's ask)
- **Created:** 2026-12-15

## Goal

Account reads as one calm page: each of the household's homes is a card, and
the home you live in holds its own week, money and kitchen. What the household
shares sits under one heading. This phone's own setting sits under another,
and the two acts with nothing to set sit in an unheaded foot. Every door the
page has today is still on it or one tap under it. The frames are the
board's [`account.html`](../../product-specs/board/account.html).

## The page

| Where | What | Kind |
|---|---|---|
| **Your homes** · `⋯` | *Start a new household*, *Join another household* (the two acts that take you out of this household) | menu, as today |
| the open card: the home you live in | name, who lives there · *Week* (the two chips) · *Money in* (said, no chevron) · *Kitchen* (`HomeKitchen.describe()`, or *not set yet*) › | card |
| a closed card per other home | name, who lives there and its money · *Move here* | a tap moves, as today |
| under the cards | *Add a home*, *Invite someone* | two chips |
| **Every home** | *Claude key* (its status) › · *Usual portions*: a `−/+` row per person, a tap on the number types one | rows |
| **This phone** (Android only) | *Send my meals to Health Connect* switch; off: *Manage in Health Connect* › | rows |
| the foot, no heading | *Replay the welcome tour* · *Sign out* · `Synced · just now` | rows, one quiet line |

- **One heading style**: green caps for a section, grey caps for a field
  inside it. No bold labels, no grey sans labels.
- **Sync** is one grey line under the foot. Waiting, stuck or refused, it
  becomes the foot's first row, amber (red when refused) and tappable, with
  today's words and acts.
- **A portion** steps a quarter at a time, ¼ to 3. A tap on the number makes
  it a field read by `parseAmount` (`3/4`, `¾`, `0.75`, `1 1/2`), rounded to
  two decimals, as the server's `numeric(4,2)` column holds it (no
  migration). A value off the quarters is kept as typed, and `−`/`+` go to
  the quarter either side of it (`⅔` → `½` or `¾`). Anything unreadable puts
  the old value back. It saves on Done or on tapping away.
- **Kitchen** is its own page, `/account/kitchen`, for the home you live in.
  Each oven is a card holding *Shelves* and *Baking sheets on a shelf* as
  `−/+` rows. *Add an oven* copies the last one, and an oven's `⋯` holds
  *Remove this oven* while there are two or more. The hob rings are three
  `−/+` rows. Every tap saves. Before it is set, it opens on
  `HomeKitchen.firstGuess`, and the first tap saves it.
- **Wide**: the home cards side by side, with *Every home* in the left
  column and *This phone* and the foot in the right, capped at a measure and
  a half. The Kitchen page is the phone page, centred at 640.
- **Offline**, or before the homes load, the open card is this phone's own
  copy of the home, with a row *Your other homes need a connection*; no other
  cards, no chips and no `⋯`.

## Owner's rulings

- Structure **C**, each home a card, chosen over a regrouped single page (A)
  and a short list of drill-in rows (B).
- The portions are `−/+` rows, and typing is wanted. A typed off-quarter value
  (`2/3`) is kept, not rounded.
- The Kitchen moves to its own page, with oven cards (over grouped stepper
  rows).
- The week stays two chips inside the open card.
- The welcome tour and Sign out go in an unheaded foot. Sync shows only when
  something is wrong.
- Health Connect is a *This phone* group, not a foot row and not under
  *Every home*: it is this phone's setting, not the household's.
- Feast's first-kitchen sheet takes the oven cards too: the kitchen is set
  one way wherever it's met.
- The release note says `no tour`.

## Acceptance criteria

- [x] `account_view.dart` draws the page above. `households_section.dart`
      draws the cards, and the `⋯` holds Start and Join only.
- [x] `planning/presentation/household_section.dart` is split. Week and
      currency go into the open card, portions under *Every home*, and the
      kitchen leaves the page.
- [x] `AnsiStepperRow` can take a typed value: opt-in, so the recipe page and
      Leftovers are unchanged. It is `PortionStepper`, passing a field as the
      row's own `value` widget; `AnsiStepperRow` itself is unchanged.
- [x] `/account/kitchen`, with oven cards. `HomeKitchen` can remove a given
      oven, with a mirrored domain test.
- [x] The tour's `account.homes` anchor sits on the cards.
- [x] Widget tests: a tap on a closed card moves; a typed `3/4` and `2/3` save
      as typed; an unreadable entry restores; the sync row appears only when
      not synced; *This phone* is absent off Android.
- [x] Forui only. Lucide icons: `house`, `doorOpen`, `chefHat`, `banknote`,
      `sparkles`, `heartPulse`, `rotateCcw`, `logOut`.
- [x] The board: once built, the frames this replaces are deleted and the
      proposed ones lose their tag. The status line is re-verified.

## Progress

- [x] Built: the page, the cards, the portions, the Kitchen page and the
      first-kitchen sheet; `readPortionFactor`, `portionStepUp`/`Down` and
      `HomeKitchen.withoutOven`, each with a domain test.
- [x] `flutter test`, `make analyze`, the format check and `make docs-check`.
- [ ] The simulator smokes `feast_test` and `week_test`, rewritten for the
      `−/+` rows, run on the simulator.
- [ ] Seen on a phone and a desk.
