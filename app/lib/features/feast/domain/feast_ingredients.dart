/// What each job of a feast's plan needs, and everything the feast needs:
/// the recipes' own lines and amounts, joined to the plan. Pure Dart.
///
/// A plan's task cites the recipe work it covers (`line:<id>`,
/// `step:<dish>.<n>`, `timer:<dish>.<n>.<m>`), and a recipe's step names its
/// lines, so a job's amounts are read from the recipe and never from the
/// job's words. The rules:
///
/// - a `line:` source is that line, whichever dish it belongs to
/// - a step's lines go to the jobs for hands covering it, or, when none
///   does, to what cooks by itself. When several cover it, a line goes to
///   those whose words name it, or to the first of them when none does
/// - a line a step only mentions again is not shown again; one it uses part
///   of says so ([FeastJobLine.part])
/// - a dish whose recipe has other steps than the plan was made from says
///   nothing by step: its numbers would point at the wrong work
library;

import 'package:meta/meta.dart';

import '../../recipes/domain/line_display.dart';
import '../../recipes/domain/method_step.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/scaling.dart';
import 'feast_plan.dart';
import 'feast_recipe_payload.dart';
import 'feast_setup.dart';

/// The recipes a feast cooks, as this week has them, and the servings every
/// one is made for.
typedef FeastCooked = ({List<Recipe> recipes, double servings});

/// One ingredient a job needs.
@immutable
class FeastJobLine {
  const FeastJobLine({
    required this.lineId,
    required this.dish,
    required this.name,
    required this.amount,
    this.part = false,
    this.optional = false,
  });

  final String lineId;

  /// The dish it is for: a job may prepare another dish's too.
  final String dish;
  final String name;

  /// `8 oz`, `1½`, `a pinch`; empty for a line with no amount at all.
  final String amount;

  /// The step uses some of it, not all.
  final bool part;
  final bool optional;

  /// The amount as the job says it: `8 oz`, or `part of 8 oz`.
  String get said => part && amount.isNotEmpty ? 'part of $amount' : amount;

  @override
  String toString() => '$said $name'.trim();
}

/// What one dish wants of an ingredient.
@immutable
class FeastDishUse {
  const FeastDishUse({
    required this.dish,
    required this.amount,
    this.note,
    this.optional = false,
  });

  /// The dish's id, as the plan names it.
  final String dish;
  final String amount;

  /// The recipe's own note: `finely chopped`.
  final String? note;
  final bool optional;
}

/// An ingredient to get out, and every dish that wants it.
@immutable
class FeastIngredient {
  const FeastIngredient({
    required this.id,
    required this.name,
    required this.uses,
  });

  final String id;
  final String name;

  /// In the feast's dish order. Never summed: each is measured out alone.
  final List<FeastDishUse> uses;
}

@immutable
class FeastIngredients {
  const FeastIngredients._(this.all, this._byTask);

  /// Reads [cooked] against the [plan] and the [setup] it was made from.
  factory FeastIngredients.of(
    FeastSetup setup,
    FeastPlan plan,
    FeastCooked cooked,
  ) {
    final dishes = <String, _Dish>{};
    for (final recipe in cooked.recipes) {
      final dish = _Dish.of(recipe, cooked.servings, setup);
      dishes.putIfAbsent(dish.id, () => dish);
    }
    return FeastIngredients._(
      _everything(dishes.values),
      _perTask(plan, dishes),
    );
  }

  static const none = FeastIngredients._([], {});

  /// Everything the feast needs, by name.
  final List<FeastIngredient> all;
  final Map<String, List<FeastJobLine>> _byTask;

  /// What the task called [taskId] needs, in the recipe's order.
  List<FeastJobLine> forTask(String taskId) => _byTask[taskId] ?? const [];
}

/// A recipe as the feast cooks it: its lines, and the lines each of its
/// steps names.
class _Dish {
  _Dish._(this.id, this.lines, this.steps, {required this.asPlanned});

  factory _Dish.of(Recipe recipe, double servings, FeastSetup setup) {
    final id = feastDishSlug(recipe.title);
    final scaled = scaleFactorFor(recipe, servings) != 1;
    final lines = <String, FeastJobLine>{};
    final items = <LineItem>[];
    for (final group in scaleGroups(recipe, servings)) {
      for (final line in group.items) {
        items.add(line);
        lines[line.id] = FeastJobLine(
          lineId: line.id,
          dish: id,
          name: _nameOf(line),
          amount: amountOfLine(line, scaled: scaled),
          optional: line.optional,
        );
      }
    }
    return _Dish._(id, items, {
      for (final (i, step) in (recipe.methodSteps ?? const []).indexed)
        '$id.${i + 1}': _linesNamed(step, lines),
    }, asPlanned: _sameSteps(id, recipe, servings, setup)).._said = lines;
  }

  final String id;

  /// Its lines at the feast's servings, in the recipe's order.
  final List<LineItem> lines;

  /// The lines each step uses, by the step's key.
  final Map<String, List<FeastJobLine>> steps;

  /// Whether its steps are the ones the plan was made from.
  final bool asPlanned;
  late final Map<String, FeastJobLine> _said;

  FeastJobLine? line(String lineId) => _said[lineId];

  /// Whether the setup's work for this dish is still its recipe's steps and
  /// timers. A setup with none for it has nothing to hold it to.
  static bool _sameSteps(
    String id,
    Recipe recipe,
    double servings,
    FeastSetup setup,
  ) {
    bool ofSteps(String s) =>
        s.startsWith('step:$id.') || s.startsWith('timer:$id.');
    final then = setup.requiredSources.where(ofSteps).toSet();
    if (then.isEmpty) return false;
    final now = feastRecipePayload(
      recipe,
      servings: servings,
    ).requiredSources.where(ofSteps).toSet();
    return then.length == now.length && then.containsAll(now);
  }

  static List<FeastJobLine> _linesNamed(
    MethodStep step,
    Map<String, FeastJobLine> lines,
  ) {
    final out = <String, FeastJobLine>{};
    for (final token in step.tokens) {
      if (token is! MethodRef) continue;
      if (token.amountRule == ChipAmountRule.hideAmount) continue;
      for (final id in token.refs) {
        final line = lines[id];
        if (line == null) continue;
        out.putIfAbsent(
          id,
          () => FeastJobLine(
            lineId: id,
            dish: line.dish,
            name: line.name,
            amount: line.amount,
            part: token.amountRule == ChipAmountRule.partial,
            optional: line.optional,
          ),
        );
      }
    }
    return out.values.toList();
  }
}

String _nameOf(LineItem line) => line.subRecipe?.title ?? line.ingredientName;

List<FeastIngredient> _everything(Iterable<_Dish> dishes) {
  final names = <String, String>{};
  final uses = <String, List<FeastDishUse>>{};
  for (final dish in dishes) {
    for (final line in dish.lines) {
      final name = _nameOf(line);
      final id = line.ingredientId ?? line.subRecipeId ?? name.toLowerCase();
      names.putIfAbsent(id, () => name);
      final note = line.note?.trim() ?? '';
      (uses[id] ??= []).add(
        FeastDishUse(
          dish: dish.id,
          amount: dish.line(line.id)?.amount ?? '',
          note: note.isEmpty ? null : note,
          optional: line.optional,
        ),
      );
    }
  }
  return [
    for (final MapEntry(key: id, value: name) in names.entries)
      FeastIngredient(id: id, name: name, uses: uses[id]!),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

Map<String, List<FeastJobLine>> _perTask(
  FeastPlan plan,
  Map<String, _Dish> dishes,
) {
  final tasks = [...plan.tasks]..sort((a, b) => a.start.compareTo(b.start));
  final out = <String, Map<String, FeastJobLine>>{};
  void give(FeastTask t, FeastJobLine line) =>
      (out[t.id] ??= {}).putIfAbsent(line.lineId, () => line);

  // The tasks covering each step, in start order.
  final covering = <String, List<FeastTask>>{};
  for (final t in tasks) {
    for (final source in t.sources) {
      if (source.startsWith('line:')) {
        final id = source.substring('line:'.length);
        for (final dish in dishes.values) {
          if (dish.line(id) case final line?) give(t, line);
        }
      } else if (_stepOf(source) case final key?) {
        final list = covering[key] ??= [];
        if (!list.contains(t)) list.add(t);
      }
    }
  }

  for (final MapEntry(:key, value: all) in covering.entries) {
    final dish = dishes[key.substring(0, key.lastIndexOf('.'))];
    if (dish == null || !dish.asPlanned) continue;
    final lines = dish.steps[key] ?? const <FeastJobLine>[];
    final hands = [
      for (final t in all)
        if (t.kind == FeastTaskKind.hands) t,
    ];
    final jobs = hands.isEmpty ? all : hands;
    for (final line in lines) {
      final named = jobs.length == 1
          ? jobs
          : [
              for (final t in jobs)
                if (_names(t.label, line, lines)) t,
            ];
      for (final t in named.isEmpty ? [jobs.first] : named) {
        give(t, line);
      }
    }
  }
  return {
    for (final MapEntry(:key, :value) in out.entries)
      key: List.unmodifiable(value.values),
  };
}

/// The method step of its own dish's recipe [task] comes from, counted from 0:
/// the first it cites. Null for a job that only gets ingredients ready.
int? feastStepOf(FeastTask task) {
  for (final source in task.sources) {
    final key = _stepOf(source);
    if (key == null) continue;
    final dot = key.lastIndexOf('.');
    if (key.substring(0, dot) != task.dish) continue;
    final n = int.tryParse(key.substring(dot + 1));
    if (n != null && n > 0) return n - 1;
  }
  return null;
}

/// The step a source is part of: `mash.1` for `step:mash.1` and for
/// `timer:mash.1.1`; null for anything else.
String? _stepOf(String source) {
  final key = switch (source.split(':')) {
    ['step', final key] => key,
    ['timer', final key] when key.contains('.') => key.substring(
      0,
      key.lastIndexOf('.'),
    ),
    _ => null,
  };
  return key != null && key.contains('.') ? key : null;
}

/// Whether a job's [label] names [line]: by its last word (`flour` of
/// *plain flour*), or by any word no other of the step's [lines] shares.
bool _names(String label, FeastJobLine line, List<FeastJobLine> lines) {
  final said = _words(label).toSet();
  final own = _words(line.name.split(RegExp('[,(]')).first);
  if (own.isEmpty) return false;
  if (said.contains(own.last)) return true;
  final others = {
    for (final o in lines)
      if (o.lineId != line.lineId) ..._words(o.name),
  };
  return own.any((w) => !others.contains(w) && said.contains(w));
}

/// [text]'s words, lower case and singular, those of three letters or more.
List<String> _words(String text) => [
  for (final w in text.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)))
    if (w.length > 2) _singular(w),
];

String _singular(String w) {
  if (w.endsWith('oes')) return w.substring(0, w.length - 2);
  if (w.endsWith('ies') && w.length > 4) {
    return '${w.substring(0, w.length - 3)}y';
  }
  if (w.endsWith('s') && !w.endsWith('ss')) return w.substring(0, w.length - 1);
  return w;
}
