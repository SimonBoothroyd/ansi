/// What's new: the notes a release carries, newest first, and which one a
/// phone shows on launch.
///
/// A note is its own tour. The bullets that name an anchor are the release
/// tour's stops, in the sheet's order; a bullet without one (a fix, a key)
/// is read on the sheet and has no stop. There is no second list to keep in
/// step with the first.
///
/// Every feature release decides whether it needs a note: a new screen, a
/// new door, or something that moves or hides what people already use gets
/// one, written by the lane that builds it (`AGENTS.md`). `scripts/ship.sh
/// docs-ready` fails a minor release whose tag has no entry here unless its
/// `docs/release.md` row says `no tour`.
library;

import 'tour.dart';

/// The mark a bullet's row wears. Named here and drawn by the sheet, which
/// maps each to its Lucide glyph.
enum NoteMark {
  users,
  house,
  mapPin,
  key,
  utensils,
  sparkles,
  listChecks,
  chefHat,
}

/// One thing a release changed, as the sheet prints it.
class NoteBullet {
  const NoteBullet({
    required this.title,
    required this.line,
    required this.mark,
    this.anchor,
    this.route,
  });

  /// The row's headline. No full stop.
  final String title;

  /// The row's sentence. `{users}` in it is the Lucide users glyph, drawn
  /// inline ([kUsersGlyph]).
  final String line;

  final NoteMark mark;

  /// The `TourAnchor` id the release tour points at, or null for a bullet
  /// with no stop.
  final String? anchor;

  /// The location the anchor lives on, which the tour goes to first.
  final String? route;

  /// Whether the release tour stops here.
  bool get onTheTour => anchor != null;
}

/// One release's note.
class ReleaseNote {
  const ReleaseNote({
    required this.id,
    required this.title,
    required this.bullets,
  });

  /// The tag the note ships in: `v0.44.0`.
  final String id;

  /// The sheet's serif title.
  final String title;

  final List<NoteBullet> bullets;

  /// `New in 0.44`: the tag without its `v` and its patch.
  String get kicker => 'New in ${id.substring(1, id.lastIndexOf('.'))}';

  /// The bullets the release tour stops at, in the sheet's order.
  List<NoteBullet> get stops => [
    for (final b in bullets)
      if (b.onTheTour) b,
  ];

  /// The sheet's tour button, `Take the tour · 3 stops`, or null when no
  /// bullet has a stop.
  String? get tourButton => switch (stops.length) {
    0 => null,
    1 => 'Take the tour · 1 stop',
    final n => 'Take the tour · $n stops',
  };

  /// The release tour: one card per stop, counted against the note's own
  /// stops.
  List<TourCard> get tour => [
    for (final (i, b) in stops.indexed)
      TourCard(
        kicker: '$kicker · ${i + 1} of ${stops.length}',
        title: b.title,
        line: b.line,
        anchor: b.anchor,
        route: b.route,
        progress: (at: i + 1, of: stops.length),
        skip: 'Skip',
        next: i == stops.length - 1 ? kTourDone : kTourNext,
      ),
  ];
}

/// The token a note's line writes for the Lucide users glyph.
const kUsersGlyph = '{users}';

/// The sheet's other button: it closes the sheet, as a drag down does.
const kNoteGotIt = 'Got it';

/// The tag beside a bullet that the release tour stops at.
const kNoteOnTheTour = 'on the tour';

/// Every release note, newest first. The first entry is the one a phone that
/// has not seen it shows.
const releaseNotes = <ReleaseNote>[
  // The jar's own row is on Cook only once there is one, so only the way in
  // has a stop.
  ReleaseNote(
    id: 'v0.53.0',
    title: 'Made ahead',
    bullets: [
      NoteBullet(
        title: 'Make a batch',
        line:
            'For spice mixes, stock or mincemeat: pick it on a day, then '
            '‘Nobody eating it? Make a batch ahead’. That week’s shop buys '
            'for it.',
        mark: NoteMark.chefHat,
        anchor: 'week.add',
        route: '/week',
      ),
      NoteBullet(
        title: 'Recipes use the jar',
        line:
            'While you have some, a recipe that needs it takes it from the '
            'jar. Nothing more to cook or buy.',
        mark: NoteMark.utensils,
      ),
      NoteBullet(
        title: 'See what’s left',
        line:
            'The bottom of Cook says about how much is in each jar, from the '
            'meals you tick, and warns when a dish needs more. Tap the amount '
            'to put it right, or ‘All gone’ when it runs out.',
        mark: NoteMark.listChecks,
      ),
    ],
  ),
  // A plan's page needs a feast's id, which a note cannot hold, so it is read
  // on the sheet and has no stop.
  ReleaseNote(
    id: 'v0.51.0',
    title: 'Feast timers and editing',
    bullets: [
      NoteBullet(
        title: 'You start the timers',
        line:
            'Tap ‘It’s in’ when you put something in the oven, and ‘It’s out’ '
            'when you take it out. They used to start on their own.',
        mark: NoteMark.utensils,
      ),
      NoteBullet(
        title: 'You can edit the plan',
        line: 'Tap the pencil to reorder, change, add or remove steps.',
        mark: NoteMark.listChecks,
      ),
      NoteBullet(
        title: 'If something goes in late',
        line:
            'Later steps move back, and dinner too if it needs to. You can '
            'undo it.',
        mark: NoteMark.chefHat,
      ),
    ],
  ),
  // Its page needs a feast's id, which a note cannot hold, so it is read on
  // the sheet and has no stop.
  ReleaseNote(
    id: 'v0.50.0',
    title: 'A feast you can read',
    bullets: [
      NoteBullet(
        title: 'The plan opens on Steps',
        line:
            'Every job in order, its instruction in full and its amounts '
            'under it.',
        mark: NoteMark.listChecks,
      ),
      NoteBullet(
        title: 'Ingredients, to get out',
        line:
            'One list for the whole feast, with what each dish needs. Check '
            'things off as you find them.',
        mark: NoteMark.utensils,
      ),
      NoteBullet(
        title: 'The lanes are under Timeline',
        line: 'The day at a glance, as it was.',
        mark: NoteMark.chefHat,
      ),
    ],
  ),
  ReleaseNote(
    id: 'v0.45.0',
    title: 'Feast',
    bullets: [
      NoteBullet(
        title: 'Make a feast',
        line:
            'Start one from ‘new feast’ on any day. Add the dishes, when you '
            'eat and how many are cooking.',
        mark: NoteMark.utensils,
        anchor: 'week.feast',
        route: kWeekRoute,
      ),
      NoteBullet(
        title: 'Claude works out the timings',
        line:
            'Prep first, then every step on the clock. It only asks about '
            'clashes, like one oven wanted at two temperatures.',
        mark: NoteMark.sparkles,
      ),
      // A plan's page needs a feast's id, which a note cannot hold, so the
      // plan is told on the door it is made from: the same hole, a second
      // card.
      NoteBullet(
        title: 'Cook from the plan',
        line:
            'Once it’s planned, its name on the Week opens the plan. Tick off '
            'each job as you go. The card at the top says what’s next.',
        mark: NoteMark.listChecks,
        anchor: 'week.feast',
        route: kWeekRoute,
      ),
      NoteBullet(
        title: 'Your kitchen is on Account',
        line:
            'Ovens, shelves and hob rings, set once for each home. Claude '
            'plans around them.',
        mark: NoteMark.chefHat,
        anchor: 'account.kitchen',
        route: kAccountTourRoute,
      ),
      NoteBullet(
        title: 'A card for each home',
        line:
            'Yours opens with its week, money and kitchen. Usual portions '
            'go up in quarters, or type your own.',
        mark: NoteMark.house,
      ),
    ],
  ),
  ReleaseNote(
    id: 'v0.44.0',
    title: 'Homes',
    bullets: [
      NoteBullet(
        title: 'Homes are on Account',
        line:
            'Open it from the $kUsersGlyph at the top of Library. Add a home '
            'or invite someone there.',
        mark: NoteMark.users,
        anchor: 'library.account',
        route: kLibraryRoute,
      ),
      NoteBullet(
        title: 'One household, more than one home',
        line:
            'Recipes and ingredients are shared. Each home keeps its own '
            'week, Shop, prices and currency.',
        mark: NoteMark.house,
        anchor: 'account.homes',
        route: kAccountTourRoute,
      ),
      NoteBullet(
        title: 'Say which home you’re in',
        line: 'Pick it on Account. Your other phones follow.',
        mark: NoteMark.mapPin,
        anchor: 'account.homes',
        route: kAccountTourRoute,
      ),
      NoteBullet(
        title: 'One Claude key per household',
        line:
            'It pays for import, receipts and Ask Ansi. One member sets it on '
            'Account.',
        mark: NoteMark.key,
      ),
    ],
  ),
];

/// The note a launch shows: the newest in [notes] whose id is not in [seen],
/// or null.
ReleaseNote? noteToShow(List<ReleaseNote> notes, Set<String> seen) {
  for (final note in notes) {
    if (!seen.contains(note.id)) return note;
  }
  return null;
}

/// The ids showing [note] marks seen: it and every note older than it, so a
/// phone that skipped releases is shown only the newest note, once.
Set<String> seenByShowing(List<ReleaseNote> notes, ReleaseNote note) {
  final at = notes.indexWhere((n) => n.id == note.id);
  return {
    note.id,
    if (at >= 0)
      for (final older in notes.skip(at + 1)) older.id,
  };
}
