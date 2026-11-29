/// How the app prints money. Pure Dart.
///
/// Money is integer minor units (cents, pence): exact, summable, and what the
/// database stores. Which currency they are in is the household's
/// (`household.currency`, 0062), so it is one value for the whole app:
/// [moneyCurrency], set by the app root from the household row and read by
/// every function below unless a caller passes one. In dollars, under a
/// dollar reads in cents (`77¢`) and a dollar or more with both places
/// (`$3.49`, `$12.00`); other currencies print the same way under their own
/// sign (`£3.49`, `77p`, `€0.77`, `CHF 3.49`).
library;

import 'package:meta/meta.dart';

/// A currency the app knows how to print. Every one offered has two decimal
/// places, which is what integer minor units can hold.
@immutable
class Currency {
  const Currency._(this.code, this._sign, this.name, {this.minorSign});

  /// A code the app has no sign for prints as itself (`ISK 3.49`).
  const Currency.unknown(this.code)
    : _sign = null,
      name = code,
      minorSign = null;

  /// The offered currency with [code], else [Currency.unknown]; USD when
  /// there is no code at all (the column's default).
  factory Currency.of(String? code) {
    final upper = code?.trim().toUpperCase();
    if (upper == null || upper.isEmpty) return usd;
    for (final c in offered) {
      if (c.code == upper) return c;
    }
    return Currency.unknown(upper);
  }

  static const usd = Currency._('USD', r'$', 'US dollar', minorSign: '¢');
  static const eur = Currency._('EUR', '€', 'Euro');
  static const gbp = Currency._('GBP', '£', 'Pound sterling', minorSign: 'p');
  static const chf = Currency._('CHF', 'CHF ', 'Swiss franc');
  static const sek = Currency._('SEK', 'SEK ', 'Swedish krona');
  static const nok = Currency._('NOK', 'NOK ', 'Norwegian krone');
  static const dkk = Currency._('DKK', 'DKK ', 'Danish krone');
  static const cad = Currency._('CAD', r'CA$', 'Canadian dollar');
  static const aud = Currency._('AUD', r'A$', 'Australian dollar');

  /// What a household may choose, most likely first.
  static const offered = [usd, eur, gbp, chf, sek, nok, dkk, cad, aud];

  /// ISO 4217, as stored.
  final String code;

  final String? _sign;

  /// What leads a figure, with its space when it is a word (`CHF `).
  String get sign => _sign ?? '$code ';

  /// The currency's name in English.
  final String name;

  /// What trails a figure under one unit (`¢`, `p`), when the currency has a
  /// sign people use for it. Without one, `€0.77`.
  final String? minorSign;

  /// The sign alone, for a chip or a field prefix (`$`, `€`, `CHF`).
  String get symbol => sign.trim();

  @override
  bool operator ==(Object other) => other is Currency && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => code;
}

Currency _current = Currency.usd;

/// The household's currency: what every money figure prints in.
Currency get moneyCurrency => _current;

/// Sets [moneyCurrency]. Only the app root calls this, from the household
/// row, and rebuilds everything under it when the value changes
/// (`test/structure/money_currency_has_one_writer_test.dart`).
void setMoneyCurrency(Currency currency) => _current = currency;

/// `$3.49`, `77¢`, `$12.00`, `-$1.00`, `0¢`; `€0.77`, `£3.49`, `77p`. The
/// sign leads the whole figure.
String formatMoney(int cents, [Currency? currency]) {
  final c = currency ?? _current;
  final sign = cents.isNegative ? '-' : '';
  final magnitude = cents.abs();
  if (magnitude < 100 && c.minorSign != null) {
    return '$sign$magnitude${c.minorSign}';
  }
  final whole = magnitude ~/ 100;
  final remainder = (magnitude % 100).toString().padLeft(2, '0');
  return '$sign${c.sign}$whole.$remainder';
}

/// [formatMoney] for a derived figure (a price per 100 g, a line's share of
/// a pack), rounded to the nearest cent. A non-finite value must never reach
/// here: derivations return a refusal instead.
String formatMoneyRounded(double cents, [Currency? currency]) =>
    formatMoney(cents.round(), currency);

/// [formatMoneyRounded] to the whole unit (`$71`, `-$8`, `€71`), for a figure
/// summed over many prices, where cents would claim false precision. Under
/// one unit it falls back to [formatMoney], because `$0` would read as free.
String formatMoneyWhole(double cents, [Currency? currency]) {
  final c = currency ?? _current;
  final rounded = cents.round();
  if (rounded.abs() < 100) return formatMoney(rounded, c);
  final sign = rounded.isNegative ? '-' : '';
  return '$sign${c.sign}${(rounded.abs() / 100).round()}';
}

/// [cents] as a price field takes it back: `349` → `3.49`, `300` → `3.00`.
/// The round trip of [parseMoney]. Integer arithmetic; non-negative. No sign:
/// the same in every currency.
String dollarsTyped(int cents) {
  final pennies = (cents % 100).toString().padLeft(2, '0');
  return '${cents ~/ 100}.$pennies';
}

/// A typed sum as whole minor units (`3.49` → 349, `3` → 300, `.5` → 50),
/// or null when [text] is not one.
///
/// Not the kitchen amount parser: a fraction and a third decimal place are
/// refused, not rounded. A comma reads as the decimal separator, and a sign
/// at either end (any offered currency's, or its code) is tolerated.
/// Nothing negative.
int? parseMoney(String text) {
  var digits = text.trim().replaceAll(',', '.');
  for (final c in {_current, ...Currency.offered}) {
    for (final mark in {c.symbol, c.code}) {
      if (digits.toUpperCase().startsWith(mark.toUpperCase())) {
        digits = digits.substring(mark.length).trimLeft();
      } else if (digits.toUpperCase().endsWith(mark.toUpperCase())) {
        digits = digits.substring(0, digits.length - mark.length).trimRight();
      }
    }
  }
  final match = RegExp(r'^([0-9]*)(?:\.([0-9]{0,2}))?$').firstMatch(digits);
  if (match == null) return null;
  final whole = match.group(1) ?? '';
  final fraction = match.group(2);
  // `.` alone or an empty field is not a sum, which differs from zero.
  if (whole.isEmpty && (fraction == null || fraction.isEmpty)) return null;
  final units = whole.isEmpty ? 0 : int.parse(whole);
  final cents = fraction == null || fraction.isEmpty
      ? 0
      : int.parse(fraction.padRight(2, '0'));
  return units * 100 + cents;
}
