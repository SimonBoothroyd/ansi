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
  const HomeMember({
    required this.id,
    required this.name,
    this.here,
    this.me = false,
  });

  /// Their `household_member` row.
  final String id;
  final String name;

  /// They live in this home. Null reads as yes, as the server's `here` does.
  final bool? here;

  /// The row is the signed-in person's own, as the server says.
  final bool me;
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

  /// Everyone in the household but the signed-in person, by name and once
  /// each, in the order the homes list them.
  List<String> get others {
    final names = <String>[];
    for (final m in [for (final h in homes) ...h.members]) {
      if (!m.me && !names.contains(m.name)) names.add(m.name);
    }
    return names;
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
  /// [currency], and the starter ingredients, and takes the person out of
  /// the household they were in, in one server transaction. The last one out
  /// deletes it. A refusal changes nothing.
  Future<String> startHousehold({
    required String name,
    required String currency,
  });

  /// Seats the person with an invite [code] (any case, dashes and spaces
  /// ignored) and takes them out of the household they were in, in one
  /// server transaction. A code that seats nobody throws [HouseholdRefused]
  /// with the server's sentence, and changes nothing.
  Future<String> joinHousehold(String code);

  /// A fresh code for the home the person lives in, replacing any unused
  /// one. Refused when the home is full.
  Future<HouseholdInvite> makeInvite();
}
