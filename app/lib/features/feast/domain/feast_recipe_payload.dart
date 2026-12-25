/// The recipe a feast breakdown reads, as the `feast` function is sent it.
/// Pure Dart.
///
/// One recipe, scaled to the servings it is cooked at: its lines with their
/// notes, its method as tokens, and the work every task of its breakdown must
/// cover (`required_sources`). It is the JSON the eval builds from a
/// household's rows (`recipesFromRows` in `evals/runner/feast_case.ts`), so a
/// breakdown measured there is the breakdown asked for here.
/// `evals/runner/__fixtures__/feast_recipe_turn.json` holds the two builders
/// to one answer, byte for byte, and the arithmetic below is the eval's own:
/// the scale is kept to four places, and so is every scaled amount.
///
/// The payload is also what a cached breakdown is keyed on
/// (`feast_breakdown_key.dart`): anything that would change the model's
/// answer is in it, and nothing else is.
library;

import 'package:meta/meta.dart';

import '../../../core/units/recipe_measure.dart';
import '../../../core/units/units.dart';
import '../../recipes/domain/method_step.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/scaling.dart';
import 'feast_setup.dart' show FeastTimer;

/// One recipe as the breakdown reads it.
@immutable
class FeastRecipePayload {
  const FeastRecipePayload({
    required this.dish,
    required this.recipeId,
    required this.servings,
    required this.json,
    required this.requiredSources,
    required this.timers,
  });

  /// [toJson] read back. Throws a [FormatException] naming what it could not
  /// read. The work to cover is the recipe's own `required_sources`.
  factory FeastRecipePayload.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('payload: expected an object');
    }
    final dish = json['dish'];
    final recipe = json['recipe'];
    final servings = json['servings'];
    final timers = json['timers'] ?? const <String, Object?>{};
    if (dish is! String || dish.trim().isEmpty) {
      throw const FormatException('payload.dish: required');
    }
    if (recipe is! Map) throw const FormatException('payload.recipe: required');
    if (servings is! num || servings <= 0) {
      throw const FormatException('payload.servings: a positive number');
    }
    if (timers is! Map) throw const FormatException('payload.timers: a map');
    final sources = recipe['required_sources'] ?? const <Object?>[];
    if (sources is! List) {
      throw const FormatException('payload.recipe.required_sources: a list');
    }
    return FeastRecipePayload(
      dish: dish,
      recipeId: '${json['recipe_id'] ?? ''}',
      servings: servings.toDouble(),
      json: Map<String, Object?>.from(recipe),
      requiredSources: [for (final s in sources) '$s'],
      timers: {
        for (final MapEntry(:key, :value) in timers.entries)
          '$key': FeastTimer.fromJson(value, 'payload.timers.$key'),
      },
    );
  }

  /// The dish id the breakdown's tasks are named by (`<dish>-1`) and its
  /// steps keyed by (`<dish>.1`).
  final String dish;

  /// The recipe it was built from. Not in [json]: the model never needs it,
  /// and an edit keeps it while changing everything else.
  final String recipeId;

  /// What every amount is scaled to.
  final double servings;

  /// The recipe as the function's `recipe` field takes it, `required_sources`
  /// last. Integral numbers are ints, so it encodes as the eval's does (`4`,
  /// never `4.0`).
  final Map<String, Object?> json;

  /// The work every breakdown task between them must cover, in recipe
  /// order: working lines, then each step and its timers.
  final List<String> requiredSources;

  /// Each timer's range, by the key its `timer:` source names.
  final Map<String, FeastTimer> timers;

  /// As a run's dish carries it to the server: `{dish, recipe_id, servings,
  /// recipe, timers}`, [json] whole under `recipe`.
  Map<String, Object?> toJson() => {
    'dish': dish,
    'recipe_id': recipeId,
    'servings': _number(servings),
    'recipe': json,
    'timers': {
      for (final MapEntry(:key, :value) in timers.entries) key: value.toJson(),
    },
  };
}

/// [recipe] at [servings], as the breakdown reads it.
///
/// Every line is sent, optional ones marked, since the breakdown cannot know
/// which a cook will leave out. A method written as plain text is sent as one
/// text token per step.
///
/// The recipe must say what it serves: a feast with a dish that does not is
/// never planned (`FeastDraft.withoutServings`).
FeastRecipePayload feastRecipePayload(
  Recipe recipe, {
  required double servings,
}) {
  final dish = feastDishSlug(recipe.title);
  final servingsBase = recipe.servingsBase;
  if (servingsBase == null) {
    throw ArgumentError.value(recipe.title, 'recipe', 'says no servings');
  }
  final scale = _round4(servings / servingsBase);
  final required = <String>[];
  final timers = <String, FeastTimer>{};

  final groups = [
    for (final group in recipe.groups)
      {
        'name': group.name,
        'lines': [for (final line in group.items) _line(line, scale, required)],
      },
  ];

  final steps = <Map<String, Object?>>[];
  final methodSteps = recipe.methodSteps;
  if (methodSteps == null) {
    for (final (i, text) in recipe.steps.indexed) {
      final key = '$dish.${i + 1}';
      required.add('step:$key');
      steps.add({
        'key': key,
        'text': text,
        'tokens': [
          {'t': 'text', 's': text},
        ],
      });
    }
  } else {
    for (final (i, step) in methodSteps.indexed) {
      final key = '$dish.${i + 1}';
      required.add('step:$key');
      steps.add(_step(step, key, scale, required, timers));
    }
  }

  return FeastRecipePayload(
    dish: dish,
    recipeId: recipe.id,
    servings: servings,
    json: {
      'dish': dish,
      'title': recipe.title,
      'servings_base': _number(servingsBase),
      'servings': _number(servings),
      'scale': _number(scale),
      'groups': groups,
      'steps': steps,
      'required_sources': List<String>.unmodifiable(required),
    },
    requiredSources: List.unmodifiable(required),
    timers: Map.unmodifiable(timers),
  );
}

Map<String, Object?> _line(LineItem line, double scale, List<String> required) {
  final unit = line.unit;
  final work = feastNoteIsWork(line.note, unit?.id);
  if (work) required.add('line:${line.id}');
  final scaled = scaleLineItem(line, scale).quantity;
  return {
    'id': line.id,
    'ingredient': line.subRecipe?.title ?? line.ingredientName,
    'quantity_base': _number(line.quantity),
    // A pinch is a pinch at any servings, and keeps the figure it was given.
    'quantity': scaled == null
        ? null
        : _number(
            unit?.family == UnitFamily.imprecise ? scaled : _round4(scaled),
          ),
    'unit': unit?.id,
    'measure': _measureLabel(line),
    'note': line.note,
    'optional': line.optional,
    'note_is_work': work,
  };
}

/// The word a line is counted in, when it is one of the household's own
/// (`clove`) or one of its target recipe's (`blob`).
String? _measureLabel(LineItem line) {
  if (!line.measureDeleted && line.measure != null) return line.measure!.label;
  final id = line.recipeMeasureId;
  if (id == null) return null;
  for (final m in line.subRecipe?.measures ?? const <RecipeMeasure>[]) {
    if (m.id == id) return m.label;
  }
  return null;
}

Map<String, Object?> _step(
  MethodStep step,
  String key,
  double scale,
  List<String> required,
  Map<String, FeastTimer> timers,
) {
  final said = StringBuffer();
  var timerN = 0;
  final tokens = <Map<String, Object?>>[];
  for (final token in step.tokens) {
    switch (token) {
      case MethodText(:final s):
        said.write(s);
        tokens.add({'t': 'text', 's': s});
      case MethodRef(:final refs, :final label, :final amountRule):
        said.write(label);
        tokens.add({
          't': 'ref',
          'refs': refs,
          'label': label,
          'mention': switch (amountRule) {
            ChipAmountRule.showAmount => 'new',
            ChipAmountRule.hideAmount => 'rementioned',
            ChipAmountRule.partial => 'fraction',
          },
        });
      case MethodTimer(:final lowSeconds, :final highSeconds):
        final timerKey = '$key.${++timerN}';
        required.add('timer:$timerKey');
        timers[timerKey] = FeastTimer(
          lowSeconds: lowSeconds,
          highSeconds: highSeconds,
        );
        said.write(feastTimerText(lowSeconds, highSeconds));
        tokens.add({
          't': 'timer',
          'key': timerKey,
          'low_seconds': lowSeconds,
          'high_seconds': highSeconds,
        });
      case MethodAmount(:final text, :final qty, :final qtyHigh, :final unit):
        said.write(text);
        tokens.add({
          't': 'amount',
          'text': text,
          'qty': _number(qty),
          'qty_high': _number(qtyHigh),
          'unit': unit,
          'qty_scaled': _number(_round4(qty * scale)),
          'qty_high_scaled': qtyHigh == null
              ? null
              : _number(_round4(qtyHigh * scale)),
        });
    }
  }
  return {'key': key, 'text': said.toString(), 'tokens': tokens};
}

/// The words that make a line's note work: something done to the ingredient
/// before it goes in, which a plan must schedule. Matched as whole words.
/// Anything else is a descriptor (`fresh`), an amount, a purpose (`for
/// greasing`) or a swap (`or use tamari`). The eval's `WORK_WORDS`, word for
/// word; a test reads the two lists side by side.
const feastWorkWords = [
  'beaten',
  'blanched',
  'boiled',
  'chopped',
  'cooked',
  'cored',
  'crushed',
  'cubed',
  'cut',
  'deseeded',
  'diced',
  'drained',
  'fried',
  'grated',
  'ground',
  'halved',
  'julienned',
  'mashed',
  'melted',
  'minced',
  'peeled',
  'pitted',
  'quartered',
  'rinsed',
  'roasted',
  'sautéed',
  'shredded',
  'sifted',
  'sliced',
  'soaked',
  'softened',
  'steamed',
  'toasted',
  'torn',
  'trimmed',
  'whisked',
  'zested',
];

final _workWord = RegExp(
  '(?<![\\p{L}])(${feastWorkWords.join('|')})(?![\\p{L}])',
  caseSensitive: false,
  unicode: true,
);

final _aSwap = RegExp(r'^or\b', caseSensitive: false);

/// Whether a line's [note] names work its recipe's tasks must cover.
///
/// A note that starts `or …` offers a swap, never work. A `to taste` line is
/// seasoning, done in the step that seasons, so its note (`freshly ground`)
/// is no task of its own. Otherwise the note is work when it holds one of
/// [feastWorkWords].
bool feastNoteIsWork(String? note, String? unitId) {
  final text = note?.trim() ?? '';
  if (text.isEmpty || _aSwap.hasMatch(text)) return false;
  if (unitId == toTaste.id) return false;
  return _workWord.hasMatch(text);
}

/// The letters a title's accents fold to, as Unicode's compatibility
/// decomposition takes them apart: `è` is `e` and a mark, while `ø` and `ß`
/// stay letters of their own and become a dash with the punctuation.
const _folds = {
  'a': 'àáâãäåāăą',
  'c': 'çćĉċč',
  'd': 'ď',
  'e': 'èéêëēĕėęě',
  'g': 'ĝğġģ',
  'h': 'ĥ',
  'i': 'ìíîïĩīĭįı',
  'j': 'ĵ',
  'k': 'ķ',
  'l': 'ĺļľ',
  'n': 'ñńņňǹ',
  'o': 'òóôõöōŏő',
  'r': 'ŕŗř',
  's': 'śŝşšș',
  't': 'ţťț',
  'u': 'ùúûüũūŭůűų',
  'w': 'ŵ',
  'y': 'ýÿŷ',
  'z': 'źżž',
};

final _foldOf = {
  for (final MapEntry(key: plain, value: accented) in _folds.entries)
    for (final rune in accented.runes) rune: plain,
};

/// A dish's id from its title: `Sage & Onion Stuffing` is
/// `sage-onion-stuffing`, `Crème Fraîche` is `creme-fraiche`. A title with no
/// letter or digit at all is `dish`.
String feastDishSlug(String title) {
  final folded = StringBuffer();
  for (final rune in title.toLowerCase().runes) {
    folded.write(_foldOf[rune] ?? String.fromCharCode(rune));
  }
  final slug = folded
      .toString()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'dish' : slug;
}

String _secondsText(int seconds) {
  if (seconds < 60 || seconds % 60 != 0) return '$seconds s';
  final m = seconds ~/ 60;
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  return m % 60 == 0 ? '$h h' : '$h h ${m % 60} min';
}

/// A timer as a step's text says it to the model: `10 min`, `45 min–50 min`.
String feastTimerText(int lowSeconds, int highSeconds) =>
    lowSeconds == highSeconds
    ? _secondsText(lowSeconds)
    : '${_secondsText(lowSeconds)}–${_secondsText(highSeconds)}';

/// [n] kept to four places, as the eval rounds it.
double _round4(double n) => (n * 10000).round() / 10000;

/// [n] as JSON writes it in the eval: a whole number is an int.
Object? _number(double? n) =>
    n != null && n.isFinite && n == n.truncateToDouble() ? n.toInt() : n;
