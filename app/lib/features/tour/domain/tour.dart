/// The welcome tour, the words every tour card shares, and what a launch
/// shows.
///
/// A card is words and a place: the `TourAnchor` id it points at and the
/// location that anchor lives on. The engine (`shared/ansi_tour.dart`) goes to
/// the location, waits a moment for the anchor, and cuts its hole there; with
/// no anchor in time the card is centred and the tour goes on.
///
/// What a phone has seen is per phone, not per person: a second phone gets
/// the welcome tour once more, and it is one tap to skip.
library;

import 'release_notes.dart';

/// Where the anchors live. Literals: the domain does not import the router.
const kLibraryRoute = '/';
const kWeekRoute = '/week';
const kCookRoute = '/cook';
const kShopRoute = '/shop';
const kAccountTourRoute = '/account';

const kTourNext = 'Next';
const kTourDone = 'Done';

/// The Account row that runs the welcome tour again.
const kReplayWelcome = 'Replay the welcome tour';

/// One card of a tour.
class TourCard {
  const TourCard({
    required this.kicker,
    required this.title,
    required this.line,
    required this.skip,
    required this.next,
    this.anchor,
    this.route,
    this.progress,
  });

  /// The mono line over the title, `2 of 6 · Week`.
  final String kicker;

  /// The serif title. No full stop.
  final String title;

  /// The sentence under it. `{users}` is drawn as the glyph ([kUsersGlyph]).
  final String line;

  /// The quiet button: it ends the tour wherever it is.
  final String skip;

  /// The primary button: the next card, or the end on the last.
  final String next;

  /// The `TourAnchor` id this card points at; null is a centred card.
  final String? anchor;

  /// The location to be on first; null stays where the app is.
  final String? route;

  /// Which dot is lit, of how many; null draws no dots.
  final ({int at, int of})? progress;
}

/// The welcome tour: the card that asks, then five stops, or six when the
/// household has two homes or more and [home] names the one this person is
/// in.
///
/// [asking] false leaves the first card out, for the Account row that runs
/// the tour again: that person already said yes.
List<TourCard> welcomeTour({
  required int homes,
  String? home,
  bool asking = true,
}) {
  final here = homes >= 2 ? home : null;
  final stops =
      <
        ({
          String section,
          String title,
          String line,
          String anchor,
          String route,
        })
      >[
        (
          section: 'Library',
          title: 'Your recipes',
          line: 'Write one, or import one from a link or a photo.',
          anchor: 'nav.library',
          route: kLibraryRoute,
        ),
        (
          section: 'Week',
          title: 'Put a meal on a day',
          line:
              'A recipe, a food or a meal out, and who’s eating. Each day adds '
              'up its kcal.',
          anchor: 'week.add',
          route: kWeekRoute,
        ),
        (
          section: 'Cook',
          title: 'What to cook, and how much',
          line: 'One batch per dish, sized for every meal it feeds.',
          anchor: 'nav.cook',
          route: kCookRoute,
        ),
        (
          section: 'Shop',
          title: 'One list for the week',
          line: 'Everything the week’s meals need, by aisle.',
          anchor: 'nav.shop',
          route: kShopRoute,
        ),
        (
          section: 'Shop',
          title: 'Count what’s in the cupboard',
          line:
              'In At home?, say how much of each you have. To buy then shows '
              'only the rest.',
          anchor: 'shop.at_home',
          route: kShopRoute,
        ),
        if (here != null)
          (
            section: 'Account',
            title: 'You’re in $here',
            line: 'Each home has its own weeks and Shop. Recipes are shared.',
            anchor: 'account.homes',
            route: kAccountTourRoute,
          ),
      ];
  final n = stops.length;
  return [
    if (asking)
      TourCard(
        kicker: 'Welcome to Ansi',
        title: 'A quick look round?',
        line: '$n stops. Replay any time from Account.',
        skip: 'Not now',
        next: 'Show me',
      ),
    for (final (i, s) in stops.indexed)
      TourCard(
        kicker: '${i + 1} of $n · ${s.section}',
        title: s.title,
        line: s.line,
        anchor: s.anchor,
        route: s.route,
        progress: (at: i + 1, of: n),
        skip: 'Skip tour',
        next: i == n - 1 ? kTourDone : kTourNext,
      ),
  ];
}

/// What this phone has seen.
class TourSeen {
  const TourSeen({this.welcome = false, this.notes = const {}});

  /// The welcome tour was finished, skipped or declined here, or the phone
  /// already had the app when tours arrived.
  final bool welcome;

  /// The release notes this phone has shown, by id.
  final Set<String> notes;
}

/// What a launch shows.
sealed class TourLaunch {
  const TourLaunch();
}

/// Nothing: everything has been seen.
final class LaunchNothing extends TourLaunch {
  const LaunchNothing();
}

/// The welcome tour, which also stands in for every note.
final class LaunchWelcome extends TourLaunch {
  const LaunchWelcome();
}

/// The what's-new sheet for [note].
final class LaunchNote extends TourLaunch {
  const LaunchNote(this.note);

  final ReleaseNote note;
}

/// The one thing a launch shows given what this phone has [seen]: the welcome
/// tour until it has been had, then the newest unseen note in [notes].
TourLaunch launchFor(TourSeen seen, List<ReleaseNote> notes) {
  if (!seen.welcome) return const LaunchWelcome();
  final note = noteToShow(notes, seen.notes);
  return note == null ? const LaunchNothing() : LaunchNote(note);
}
