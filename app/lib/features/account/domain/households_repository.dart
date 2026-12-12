/// The household a person is in, its homes, and the doors that change them.
/// Pure Dart.
///
/// A person is in one household (its people, their shared food and its
/// homes) and lives in one of its homes (ADR-0020). Everything here is a
/// server fact, so every door is online-only. Following a move on this phone
/// is the session's job (`SessionController.switchHousehold`); these only ask
/// the server.
library;

/// One person on a home's roster.
class HomeMember {
  const HomeMember({required this.id, required this.name, this.here});

  /// Their `household_member` row.
  final String id;
  final String name;

  /// They live in this home. Null reads as yes, as the server's `here` does.
  final bool? here;
}

/// One of the household's homes: where it cooks.
class Home {
  const Home({
    required this.id,
    required this.name,
    required this.currency,
    required this.weekStartsOn,
    required this.members,
  });

  /// Its `household` row.
  final String id;
  final String name;

  /// ISO 4217 code its money is in.
  final String currency;

  /// ISO weekday, 1 = Monday.
  final int weekStartsOn;

  /// Its roster, in roster order.
  final List<HomeMember> members;

  /// The names of the people who live here, in roster order.
  List<String> get livingHere => [
    for (final m in members)
      if (m.here ?? true) m.name,
  ];
}

/// The signed-in person's household: its homes, in the order they were made.
/// It has no name of its own and is shown by its homes (`Oak Road · Lisbon`).
class Household {
  const Household({required this.homes});

  final List<Home> homes;

  String get name => homes.map((h) => h.name).join(' · ');

  /// Everyone in the household but the person whose member row is [memberId],
  /// by name and once each, in the order the homes list them.
  ///
  /// A person can have a row in more than one home, each with its own id, so
  /// their other rows are told apart by their name. With no [memberId] there
  /// is nobody to leave out.
  List<String> othersThan(String? memberId) {
    final everyone = [for (final h in homes) ...h.members];
    final mine = everyone.where((m) => m.id == memberId).firstOrNull?.name;
    final others = <String>[];
    for (final m in everyone) {
      if (m.id == memberId || m.name == mine || others.contains(m.name)) {
        continue;
      }
      others.add(m.name);
    }
    return others;
  }
}

/// A one-use code that seats one person in a home.
class HouseholdInvite {
  const HouseholdInvite({required this.code, required this.expiresAt});

  /// Eight characters, as the server issued them.
  final String code;
  final DateTime expiresAt;

  /// `ABCD-EFGH`: read aloud or typed in two halves.
  String get display =>
      code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;
}

/// Why a code seated nobody.
enum JoinRefusal {
  unknown('That code doesn’t match a household. Check it and try again.'),
  expired('That code has run out. Ask for a new one.'),
  used('That code has already been used. Ask for a new one.'),
  full('That home already has two people.'),
  slowDown('Too many codes that didn’t match. Try again in an hour.');

  const JoinRefusal(this.message);

  final String message;

  /// The server's word for it (`join_household`), or null for one this build
  /// does not know.
  static JoinRefusal? fromWire(String? word) => switch (word) {
    'unknown' => unknown,
    'expired' => expired,
    'used' => used,
    'full' => full,
    'slow_down' => slowDown,
    _ => null,
  };
}

/// The server refused a household change, and says why in [message] (a
/// sentence for the person, not a code).
class HouseholdRefused implements Exception {
  const HouseholdRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The household door. Every method is a server call and throws when the
/// server cannot be reached; a refusal the person can act on is a
/// [HouseholdRefused]. Each change returns the home the person is in
/// afterwards, for the session to follow.
abstract interface class HouseholdsRepository {
  /// The person's household and its homes (`my_household()`).
  Future<Household> household();

  /// Moves the person to live in [homeId], a home of their household.
  Future<String> moveTo(String homeId);

  /// Adds a home named [name], its money in [currency], to the household
  /// [from] is a home of, and moves the person there. Its weeks, Shop,
  /// receipts and prices start empty; the recipes and ingredients are
  /// already the household's.
  Future<String> addHome({
    required String name,
    required String currency,
    required String from,
  });

  /// Starts a fresh household with a first home named [name], its money in
  /// [currency], and the starter ingredients, then takes the person out of
  /// the household they were in. The last one out deletes it.
  Future<String> startHousehold({
    required String name,
    required String currency,
  });

  /// Seats the person with an invite [code] (any case, dashes and spaces
  /// ignored) and, when the code is for another household, takes them out of
  /// the one they were in. A code that seats nobody throws
  /// [HouseholdRefused] with its [JoinRefusal] message, and changes nothing.
  Future<String> joinHousehold(String code);

  /// A fresh code for the home the person lives in, replacing any unused
  /// one. Refused when the home is full.
  Future<HouseholdInvite> makeInvite();
}
