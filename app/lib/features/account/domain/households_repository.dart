/// The households a person is in, and the doors between them (0062). Pure
/// Dart.
///
/// A person owns at most one household and may be in others by invite; each
/// phone is in one of them at a time. Everything here is a server fact, so
/// every door is online-only. Moving the phone itself is the session's job
/// (`SessionController.switchHousehold`); these only ask the server.
library;

/// One household the signed-in person is in.
class HouseholdChoice {
  const HouseholdChoice({
    required this.id,
    required this.name,
    required this.currency,
    required this.owns,
    required this.current,
    required this.memberNames,
  });

  final String id;
  final String name;

  /// ISO 4217 code its money is in.
  final String currency;

  /// The person made it (their one own household).
  final bool owns;

  /// The household this phone is in.
  final bool current;

  /// Its members' display names, in roster order.
  final List<String> memberNames;

  /// A household seats two people.
  static const seats = 2;

  bool get hasRoom => memberNames.length < seats;
}

/// A one-use code that seats one person in a household.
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
  full('That household already has two people.'),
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

/// The households door. Every method is a server call and throws when the
/// server cannot be reached; a refusal the person can act on is a
/// [HouseholdRefused].
abstract interface class HouseholdsRepository {
  /// Every household the person is in, the phone's own marked
  /// [HouseholdChoice.current].
  Future<List<HouseholdChoice>> households();

  /// Makes the person's own household, named [name], its money in
  /// [currency]. With [shareFrom], it shares that household's cookbook
  /// (recipes, books and ingredients: one set, edited from either) and starts
  /// on its week start; without, it gets the starter ingredients. Weeks,
  /// shopping, receipts and prices are its own either way. Records it as this
  /// phone's choice and returns its id. Refused when they already own one.
  Future<String> createHousehold({
    required String name,
    required String currency,
    String? shareFrom,
  });

  /// Seats the person with an invite [code] (any case, dashes and spaces
  /// ignored), records it as this phone's choice, and returns the household.
  /// A code that seats nobody throws [HouseholdRefused] with its
  /// [JoinRefusal] message.
  Future<String> joinWithCode(String code);

  /// Records [householdId] as this phone's choice and returns it.
  Future<String> chooseHousehold(String householdId);

  /// A fresh code for this phone's household, replacing any unused one.
  /// Refused when both seats are taken.
  Future<HouseholdInvite> makeInvite();

  /// Leaves [householdId]: never the person's last, and their own only when
  /// nobody else is in it (it then goes too). Returns the household this
  /// phone is in afterwards.
  Future<String> leaveHousehold(String householdId);
}
