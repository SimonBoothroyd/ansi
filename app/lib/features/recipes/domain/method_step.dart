/// Tokenized method steps and the chip fold. Pure Dart.
///
/// A method is stored in `recipe.steps` (jsonb) as token streams: [MethodText],
/// [MethodRef] chips referencing line items by id, and [MethodTimer]s.
/// [foldMethod] renders them; there is no render-time text matching (ADR-0004).
///
/// A chip's number is derived live from its line: a step-named [StepPortion]
/// wins; else the line's scaled quantity shows when `amountRule ==
/// ChipAmountRule.showAmount`; else none. A collective chip (more than one ref)
/// shows no number and carries its [MethodChipSpan.constituents].
library;

// The library doc above spells out the fold rules as prose; a few of its
// sentences run past 80 cols and read worse hard-wrapped.
// ignore_for_file: lines_longer_than_80_chars

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/units/number_format.dart';
import '../../../core/units/unit_words.dart';
import '../../../core/units/units.dart';
import 'line_display.dart';
import 'recipe.dart';
import 'scaling.dart';

part 'method_step.freezed.dart';
part 'method_step.g.dart';

/// Whether a chip shows its line's amount: the first mention in a step shows
/// it, later ones only name the line. The JSON values are the wire contract's
/// and must not change. [partial] (JSON `"fraction"`) folds like [hideAmount];
/// such a ref usually carries a [StepPortion].
enum ChipAmountRule {
  @JsonValue('new')
  showAmount,
  @JsonValue('rementioned')
  hideAmount,
  @JsonValue('fraction')
  partial,
}

/// A sub-amount a step names for one chip: a number from the prose or a
/// relative [qualifier], never both.
@freezed
abstract class StepPortion with _$StepPortion {
  const factory StepPortion({
    double? qty,
    double? qtyLow,
    double? qtyHigh,
    String? unit,
    String? qualifier,
  }) = _StepPortion;

  factory StepPortion.fromJson(Map<String, Object?> json) =>
      _$StepPortionFromJson(json);
}

/// A stored step token. Refs are by `line_item_id`; the discriminator is `t`.
@Freezed(unionKey: 't')
sealed class MethodToken with _$MethodToken {
  const factory MethodToken.text({required String s}) = MethodText;

  /// A chip. [refs] holds the referenced `line_item_id`s; more than one is a
  /// collective chip with no number.
  const factory MethodToken.ref({
    required List<String> refs,
    required String label,

    /// Whether this chip shows its line's amount. The JSON key is `mention`.
    @JsonKey(name: 'mention')
    @Default(ChipAmountRule.showAmount)
    ChipAmountRule amountRule,
    StepPortion? portion,
  }) = MethodRef;

  const factory MethodToken.timer({
    required int lowSeconds,
    required int highSeconds,
  }) = MethodTimer;

  /// A step's own amount of something that is no line: "one empty can" of
  /// water, "4 tablespoons" of the pasta water. It scales with the servings
  /// and is never bought, costed or counted. [text] is the words as written,
  /// printed as they are at the recipe's own servings; [qty] (to [qtyHigh] for
  /// a range) of [unit] is what scales. [unit] is the step's word, a catalog
  /// unit or any other (`can`, `handful`).
  const factory MethodToken.amount({
    required String text,
    required double qty,
    double? qtyHigh,
    String? unit,
  }) = MethodAmount;

  /// A stored token. A kind this build does not know reads as its words, so
  /// a step a newer build wrote never stops an older one from opening the
  /// recipe.
  factory MethodToken.fromJson(Map<String, Object?> json) =>
      switch (json['t']) {
        'text' || 'ref' || 'timer' || 'amount' => _$MethodTokenFromJson(json),
        _ => MethodToken.text(s: _wordsOf(json)),
      };
}

/// The words an unknown token carries, by the keys the known kinds use.
String _wordsOf(Map<String, Object?> json) {
  for (final key in const ['text', 's', 'label']) {
    if (json[key] case final String words) return words;
  }
  return '';
}

@freezed
abstract class MethodStep with _$MethodStep {
  const factory MethodStep({
    @Default(<MethodToken>[]) List<MethodToken> tokens,
  }) = _MethodStep;

  factory MethodStep.fromJson(Map<String, Object?> json) =>
      _$MethodStepFromJson(json);
}

// --- The fold ----------------------------------------------------------------

/// A rendered piece of a folded step, already formatted.
sealed class MethodSpan {
  const MethodSpan();
}

/// Plain prose.
class MethodTextSpan extends MethodSpan {
  const MethodTextSpan(this.text);
  final String text;
}

/// An ingredient chip. [amount] is null for a quantity-less or collective chip.
///
/// [constituents] is non-empty only for a collective chip: the display names,
/// in ref order, of the lines that still resolve. A named collective draws its
/// label then the constituents in parentheses; a blank-labelled one draws the
/// constituents as the chip run, with any [amount] on the first.
class MethodChipSpan extends MethodSpan {
  const MethodChipSpan({
    required this.label,
    this.amount,
    this.constituents = const [],
    this.lineIds = const [],
  });
  final String label;
  final String? amount;
  final List<String> constituents;

  /// The line ids the chip resolved to, in ref order, parallel to
  /// [constituents]. Lets a view tell whether a chip's line is left out this
  /// week.
  final List<String> lineIds;
}

/// A step's own amount ([MethodAmount]), already formatted: as written at the
/// recipe's own servings, the scaled figure and word otherwise.
class MethodAmountSpan extends MethodSpan {
  const MethodAmountSpan(this.text);
  final String text;
}

/// A timer chip, its span already formatted ("6–8 min"), with the seconds it
/// was folded from so a tap can start it.
class MethodTimerSpan extends MethodSpan {
  const MethodTimerSpan(
    this.text, {
    required this.lowSeconds,
    required this.highSeconds,
  });
  final String text;
  final int lowSeconds;
  final int highSeconds;
}

/// Folds one [step] into render-ready spans, deriving each chip's number from
/// [lineById] scaled by [factor].
List<MethodSpan> foldMethod(
  MethodStep step, {
  required Map<String, LineItem> lineById,
  double factor = 1,
}) {
  final spans = <MethodSpan>[];
  for (final token in step.tokens) {
    switch (token) {
      case MethodText(:final s):
        spans.add(MethodTextSpan(s));
      case MethodTimer(:final lowSeconds, :final highSeconds):
        spans.add(
          MethodTimerSpan(
            formatTimerRange(lowSeconds, highSeconds),
            lowSeconds: lowSeconds,
            highSeconds: highSeconds,
          ),
        );
      case MethodAmount(:final text, :final qty, :final qtyHigh, :final unit):
        spans.add(
          MethodAmountSpan(stepAmountText(text, qty, qtyHigh, unit, factor)),
        );
      case MethodRef(
        :final refs,
        :final label,
        :final amountRule,
        :final portion,
      ):
        spans.add(
          MethodChipSpan(
            label: _chipLabel(label, refs, lineById),
            amount: _chipAmount(refs, amountRule, portion, lineById, factor),
            constituents: _constituents(refs, lineById),
            lineIds: _resolvedRefs(refs, lineById),
          ),
        );
    }
  }
  return spans;
}

/// A chip's label. The token's own [label] wins; a blank label on a single ref
/// falls back to the line's ingredient name, so a chip never renders as a bare
/// number. A blank collective stays blank and [_constituents] carries the
/// names: one joined label would be an unbreakable box wider than a phone. An
/// id lookup, never text matching (ADR-0004).
String _chipLabel(
  String label,
  List<String> refs,
  Map<String, LineItem> lineById,
) {
  final given = label.trim();
  if (given.isNotEmpty) return given;
  if (refs.length > 1) return '';
  return _resolvedNames(refs, lineById).join(', ');
}

/// The lines a collective chip stands for, in ref order. Empty for a single
/// ref.
List<String> _constituents(List<String> refs, Map<String, LineItem> lineById) {
  if (refs.length < 2) return const [];
  return _resolvedNames(refs, lineById);
}

/// The ingredient display names [refs] resolve to, in ref order, skipping any
/// that do not resolve.
List<String> _resolvedNames(List<String> refs, Map<String, LineItem> lineById) {
  final names = <String>[];
  for (final ref in refs) {
    final name = lineById[ref]?.ingredientName.trim() ?? '';
    if (name.isNotEmpty) names.add(name);
  }
  return names;
}

/// The refs [_resolvedNames] kept, in the same order.
List<String> _resolvedRefs(List<String> refs, Map<String, LineItem> lineById) {
  final resolved = <String>[];
  for (final ref in refs) {
    final name = lineById[ref]?.ingredientName.trim() ?? '';
    if (name.isNotEmpty) resolved.add(ref);
  }
  return resolved;
}

/// The number a chip renders, or null when it is quantity-less.
String? _chipAmount(
  List<String> refs,
  ChipAmountRule amountRule,
  StepPortion? portion,
  Map<String, LineItem> lineById,
  double factor,
) {
  // A step-named portion always wins — its number is source-derived prose.
  if (portion != null) return _formatPortion(portion, factor);
  // A collective chip ("the remaining ingredients") never shows a number.
  if (refs.length != 1) return null;
  // Otherwise the line's own quantity, but only on the first mention.
  if (amountRule != ChipAmountRule.showAmount) return null;
  final line = lineById[refs.single];
  if (line == null) return null;
  return _formatLineAmount(line, factor);
}

/// The line's scaled amount as a chip shows it: a count as a bare number, an
/// imprecise unit as its word, otherwise "num unit". A numberless line shows
/// its unit label. Scaled, it reads as a cook measures it ([amountOfLine]).
String? _formatLineAmount(LineItem line, double factor) {
  final measure = line.measure;
  final word = recipeMeasureOfLine(line);
  final unit = line.unit;
  final qty = line.quantity;
  if (qty == null) {
    if (unit?.family == UnitFamily.imprecise) return unit?.label;
    return measure?.label ?? word?.label;
  }
  // `batch` reads like any other unit here; batch↔yield math belongs to the
  // cook plan.
  return amountOfLine(scaleLineItem(line, factor), scaled: factor != 1);
}

/// A step's own portion ("2 tbsp of the oil"), scaled. As written it prints
/// as written; scaled, a catalog unit rounds to its measuring set (and may
/// step down a spoon), anything else to quarters, thirds and eighths.
String? _formatPortion(StepPortion portion, double factor) {
  final word = portion.unit;
  final suffix = word == null || word.isEmpty ? '' : ' $word';
  final unit = word == null ? null : unitFromLabel(word);
  String end(double amount) {
    if (factor == 1) return formatAmount(amount);
    if (unit != null && unit.isMetric) return formatNumber(amount);
    return kitchenAmount(amount);
  }

  if (portion.qty case final qty?) {
    final amount = qty * factor;
    if (factor == 1 || unit == null || unit.ratioToBase == null) {
      return '${end(amount)}$suffix';
    }
    final k = kitchenAmountIn(amount, unit);
    // Still the step's own spoon: keep the step's own spelling of it.
    if (k.unit == unit) return '${k.amount}$suffix';
    return k.amount.isEmpty ? k.unit.label : '${k.amount} ${k.unit.label}';
  }
  if (portion.qtyLow != null && portion.qtyHigh != null) {
    final low = end(portion.qtyLow! * factor);
    final high = end(portion.qtyHigh! * factor);
    return '$low–$high$suffix';
  }
  // A relative word ("half", "for garnish") renders as written.
  return portion.qualifier;
}

/// A step's own amount as the page prints it: [text] as written at [factor]
/// 1, otherwise the scaled figure in its word, rounded as a cook measures it
/// exactly as a line's amount is.
///
/// - A vague word (`handful`, `pinch`) never scales: [text] as written.
/// - From half a cup, a spoon amount is said in cups (`12–15 tbsp` is
///   `¾–1 cup`).
/// - The step's own word agrees with its figure (`2 mugs`, `½ can`,
///   `1 tablespoon`); a catalog label stays as a chip prints it (`2 cup`).
/// - With no word, only the number in [text] changes (`3 eggs` → `¾ eggs`).
String stepAmountText(
  String text,
  double qty,
  double? qtyHigh,
  String? word,
  double factor,
) {
  if (factor == 1) return text;
  final said = word?.trim() ?? '';
  final unit = said.isEmpty ? null : unitFromLabel(said) ?? unitFromWord(said);
  if (unit != null && unit.family == UnitFamily.imprecise) return text;
  var low = qty * factor;
  var high = qtyHigh == null ? null : qtyHigh * factor;
  var measure = unit;
  // From half a cup, a spoon is said in cups.
  if (unit == tbsp || unit == tsp) {
    final ratio = unit!.ratioToBase! / cup.ratioToBase!;
    if (low * ratio >= 0.5) {
      low *= ratio;
      high = high == null ? null : high * ratio;
      measure = cup;
    }
  }

  // The words after the figure: the step's own word, agreeing with it, or
  // the catalog label of the unit the figure landed in.
  String wordFor(Unit? landed, String figure) {
    if (landed == null || landed == unit) {
      if (said.isEmpty) return '';
      final isLabel =
          unit != null &&
          unit.ratioToBase != null &&
          (said.toLowerCase() == unit.label.toLowerCase() ||
              said.toLowerCase() == unit.id.toLowerCase());
      if (isLabel && measure == unit) return said;
      if (measure != unit) return measure!.label;
      return _agree(said, _figureValue(figure) > 1);
    }
    return landed.label;
  }

  String withWord(String figure, Unit? landed) {
    final w = wordFor(landed, figure);
    if (w.isNotEmpty) return '$figure $w';
    // No word: put the figure where the step's number was.
    return _replaceNumber(text, figure) ?? figure;
  }

  if (high == null) {
    if (measure == null || measure.family == UnitFamily.imprecise) {
      return withWord(kitchenAmount(low), null);
    }
    final k = kitchenAmountIn(low, measure);
    if (k.amount.isEmpty) return k.unit.label;
    return withWord(k.amount, k.unit == measure ? null : k.unit);
  }
  if (measure == null || measure.family == UnitFamily.imprecise) {
    final a = kitchenAmount(low);
    final b = kitchenAmount(high);
    return withWord(a == b ? a : '$a–$b', null);
  }
  final r = kitchenRangeIn(low, high, measure);
  final figure = r.high == null ? r.low : '${r.low}–${r.high}';
  return withWord(figure, r.unit == measure ? null : r.unit);
}

const _fractionGlyphs = <String, double>{
  '½': 1 / 2,
  '¼': 1 / 4,
  '¾': 3 / 4,
  '⅓': 1 / 3,
  '⅔': 2 / 3,
  '⅛': 1 / 8,
  '⅜': 3 / 8,
  '⅝': 5 / 8,
  '⅞': 7 / 8,
};

/// The largest number a printed figure says: `1½` is 1.5, `¾–1` is 1.
double _figureValue(String figure) {
  var best = 0.0;
  for (final part in figure.split('–')) {
    final m = RegExp(r'^\s*(\d+(?:\.\d+)?)?\s*([½¼¾⅓⅔⅛⅜⅝⅞])?').firstMatch(part);
    final whole = double.tryParse(m?.group(1) ?? '') ?? 0;
    final frac = _fractionGlyphs[m?.group(2)] ?? 0;
    if (whole + frac > best) best = whole + frac;
  }
  return best;
}

/// [word] in the number [many] asks for: `mug`/`mugs`, `glass`/`glasses`. A
/// phrase agrees on its last word.
String _agree(String word, bool many) {
  final space = word.lastIndexOf(' ');
  final head = space < 0 ? '' : word.substring(0, space + 1);
  final last = word.substring(space + 1);
  final lower = last.toLowerCase();
  String singular;
  if (RegExp(r'(?:ss|x|z|ch|sh)es$').hasMatch(lower)) {
    singular = last.substring(0, last.length - 2);
  } else if (lower.length > 4 && lower.endsWith('ies')) {
    singular = '${last.substring(0, last.length - 3)}y';
  } else if (lower.endsWith('s') && !lower.endsWith('ss')) {
    singular = last.substring(0, last.length - 1);
  } else {
    singular = last;
  }
  if (!many) return '$head$singular';
  final s = singular.toLowerCase();
  if (RegExp(r'(?:s|x|z|ch|sh)$').hasMatch(s)) return '$head${singular}es';
  if (RegExp(r'[^aeiou]y$').hasMatch(s)) {
    return '$head${singular.substring(0, singular.length - 1)}ies';
  }
  return '$head${singular}s';
}

/// [text] with its first printed number (`3`, `1 1/2`, `1½`, `½`, `one`)
/// swapped for [figure], or null when it prints none.
String? _replaceNumber(String text, String figure) {
  final m = RegExp(
    r'\d+\s+\d+/\d+|\d+/\d+|\d+(?:\.\d+)?(?:\s*[½¼¾⅓⅔⅛⅜⅝⅞])?|[½¼¾⅓⅔⅛⅜⅝⅞]|'
    r'\b(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  return text.replaceRange(m.start, m.end, figure);
}

/// A timer span: "6 min", "6–8 min", "2 h 30 min"; a sub-minute time keeps its
/// seconds.
String formatTimerRange(int lowSeconds, int highSeconds) {
  if (lowSeconds == highSeconds) return formatDuration(lowSeconds);
  return '${_formatDurationValue(lowSeconds)}–${formatDuration(highSeconds)}';
}

/// One duration: "35 min", "1 h 10 min", "2 h". Shared with the recipe page's
/// time chips and the header form's steppers.
String formatDuration(int seconds) {
  if (seconds < 60) return '$seconds s';
  final minutes = seconds ~/ 60;
  final remMinutes = minutes % 60;
  if (seconds % 60 != 0) {
    // Uncommon; keep it honest rather than rounding a printed time away.
    return '$minutes min ${seconds % 60} s';
  }
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  return remMinutes == 0 ? '$hours h' : '$hours h $remMinutes min';
}

/// A range endpoint's value; the low end drops "min" when both ends share it.
String _formatDurationValue(int seconds) {
  if (seconds < 60 || seconds % 60 != 0) return formatDuration(seconds);
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes';
  return formatDuration(seconds);
}
