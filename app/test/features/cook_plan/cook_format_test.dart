import 'package:ansi/core/units/recipe_measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/cook_plan/presentation/cook_format.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:ansi/shared/week_strip_days.dart';
import 'package:flutter_test/flutter_test.dart';

CookSession _session({
  required int cookDay,
  required List<CoveredMeal> covers,
  int? keeps,
  bool freezable = false,
  int? freezerDays,
  double servings = 2,
}) => CookSession(
  recipeId: 'r',
  recipeTitle: 'Dish',
  servingsBase: servings,
  cookDay: cookDay,
  keepsForDays: keeps,
  freezable: freezable,
  freezerDays: freezerDays,
  covers: covers,
);

CoveredMeal _meal(int day, String slot, double portions) =>
    CoveredMeal(dayOfWeek: day, mealSlot: slot, portions: portions);

void main() {
  group('batchSize', () {
    test('whole batches are a factor', () {
      expect(batchSize(1, 4), '×1');
      expect(batchSize(2, 8), '×2');
      expect(batchTick(2, 8), '×2');
    });

    test('a part batch is its portions, never a decimal factor', () {
      expect(batchSize(0.4375, 1.75), '1¾ portions');
      expect(batchSize(1.75, 7), '7 portions');
      expect(batchSize(0.875, 1.75), '1¾ portions');
      expect(batchTick(0.4375, 1.75), '1¾');
      expect(batchSize(0.25, 1), '1 portion');
    });
  });

  group('formatScale', () {
    test('trims trailing zeros', () {
      expect(formatScale(1), '×1');
      expect(formatScale(1.5), '×1½');
      expect(formatScale(0.75), '×¾');
      expect(formatScale(2), '×2');
    });
  });

  group('coversLine', () {
    test('a single portion reads singular', () {
      final s = _session(cookDay: 0, keeps: 3, covers: [_meal(0, 'Dinner', 1)]);
      expect(coversLine(s, WeekShape.monday), 'covers Mon dinner · 1 portion');
    });

    test('collapses a shared slot to one label', () {
      final s = _session(
        cookDay: 1,
        keeps: 6,
        covers: [_meal(1, 'Dinner', 2), _meal(5, 'Dinner', 2)],
      );
      expect(
        coversLine(s, WeekShape.monday),
        'covers Tue + Sat dinner · 4 portions',
      );
    });

    test('spells out mixed slots', () {
      final s = _session(
        cookDay: 0,
        keeps: 6,
        covers: [_meal(0, 'Dinner', 2), _meal(3, 'Lunch', 1)],
      );
      expect(
        coversLine(s, WeekShape.monday),
        'covers Mon dinner + Thu lunch · 3 portions',
      );
    });
  });

  test('a meal of the next week the batch folds in is next Thu', () {
    final s = _session(
      cookDay: 5,
      keeps: 3,
      freezable: true,
      covers: [_meal(5, 'Breakfast', 2), _meal(10, 'Breakfast', 2)],
    );
    expect(
      coversLine(s, WeekShape.sunday),
      'covers Fri + next Wed breakfast · 4 portions',
    );
    expect(
      coversLine(
        _session(
          cookDay: 6,
          covers: [_meal(6, 'Breakfast', 2), _meal(11, 'Breakfast', 2)],
        ),
        WeekShape.sunday,
      ),
      'covers Sat + next Thu breakfast · 4 portions',
    );
  });

  group('the whole-batch switch', () {
    // 1¾ portions of a serves-4 recipe (×0.44), or ×1 with 2¼ spare.
    final session = _session(
      cookDay: 0,
      covers: [_meal(0, 'Dinner', 1.75)],
      servings: 4,
    );

    test('names the exact side in portions, never its factor', () {
      expect(
        wholeBatchChoice(wholeBatchNudgeFor(session)!, plannedPortions: 1.75),
        (exact: '1¾ portions', whole: '×1 whole batch'),
      );
    });

    test('the exact side covers the portions planned', () {
      final speech = SessionSpeech.of(session, WeekShape.monday);
      expect(speech.wholeBatchShown, isFalse);
      expect(speech.covers, 'covers Mon dinner · 1¾ portions');
      expect(speech.scale, '1¾ portions');
      expect(speech.trackScale, '1¾');
      expect(speech.wholeBatch?.exact, '1¾ portions');
    });

    test('the whole side says the portions spare', () {
      final speech = SessionSpeech.of(
        session.copyWith(wholeBatch: true),
        WeekShape.monday,
      );
      expect(speech.wholeBatchShown, isTrue);
      expect(speech.covers, 'covers Mon dinner · 2¼ portions spare');
      expect(speech.scale, '×1');
      expect(speech.trackScale, '×1');
      // One whole recipe goes without saying.
      expect(speech.scaleShown, isFalse);
      expect(speech.wholeBatch, isNotNull);
    });

    test('a whole factor offers no switch', () {
      final whole = _session(
        cookDay: 0,
        covers: [_meal(0, 'Dinner', 4)],
        servings: 4,
      );
      expect(SessionSpeech.of(whole, WeekShape.monday).wholeBatch, isNull);
    });
  });

  group('recipeSummaryLine', () {
    test('lists portions and shelf-life descriptors', () {
      const recipe = RecipeCookPlan(
        recipeId: 'r',
        title: 'Ragù',
        servingsBase: 2,
        keepsForDays: 4,
        freezable: true,
        sessions: [
          CookSession(
            recipeId: 'r',
            recipeTitle: 'Ragù',
            servingsBase: 2,
            cookDay: 1,
            keepsForDays: 4,
            freezable: true,
            covers: [
              CoveredMeal(dayOfWeek: 1, mealSlot: 'Dinner', portions: 4),
            ],
          ),
        ],
      );
      expect(
        recipeSummaryLine(recipe),
        '4 portions across the week · keeps 4 d · freezable',
      );
    });

    test('counts what the week plans, not what a pot made or a later week '
        'eats', () {
      // Cooked Sunday for Sun and Wed (made 4), Wed then cooked fresh: the
      // pot still says 4, but the week plans Sun 2 and Wed 2. And a pot
      // cooked Saturday for next Thursday too.
      final recipe = RecipeCookPlan(
        recipeId: 'r',
        title: 'Curry',
        servingsBase: 2,
        sessions: [
          _session(
            cookDay: 0,
            covers: [_meal(0, 'Dinner', 2)],
          ).copyWith(made: 4, cookingId: 'c'),
          _session(cookDay: 3, covers: [_meal(3, 'Dinner', 2)]),
          _session(
            cookDay: 6,
            covers: [_meal(6, 'Dinner', 2), _meal(10, 'Dinner', 2)],
          ),
        ],
      );
      expect(recipeSummaryLine(recipe), '6 portions across the week');
    });
  });

  group('CookTimelineSpec', () {
    test('a frozen session has an amber tail (to Sat), no gone tail', () {
      // Cook Tue(1), keeps 3 → fresh to Fri(4); Sat(5) frozen → amber Fri→Sat.
      final s = _session(
        cookDay: 1,
        keeps: 3,
        freezable: true,
        covers: [_meal(1, 'Dinner', 2), _meal(5, 'Dinner', 2)],
      );
      final spec = CookTimelineSpec.of(s);
      expect(spec.cookDay, 1);
      expect(spec.coveredDays, [1, 5]);
      expect(spec.freshTo, 4);
      expect(spec.frozenTo, 5); // amber reaches Saturday
      expect(spec.hasGone, isFalse);
    });

    test('a fresh session shows a gone tail where the window runs out', () {
      // Cook Mon(0), keeps 4 → fresh to Fri(4), then hatched to Sunday.
      final s = _session(
        cookDay: 0,
        keeps: 4,
        covers: [_meal(0, 'Dinner', 2), _meal(3, 'Dinner', 2)],
      );
      final spec = CookTimelineSpec.of(s);
      expect(spec.freshTo, 4);
      expect(spec.frozenTo, 4); // no amber
      expect(spec.hasGone, isTrue);
      expect(spec.coveredDays, [0, 3]);
    });

    test('a window reaching Sunday shows no gone tail', () {
      // Cook Fri(4), keeps 3 → fresh to Sun(6+ clamps to 6): no gone.
      final s = _session(cookDay: 4, keeps: 3, covers: [_meal(4, 'Dinner', 2)]);
      final spec = CookTimelineSpec.of(s);
      expect(spec.freshTo, 6);
      expect(spec.hasGone, isFalse);
    });

    test('unknown shelf life spans to the last meal, no tail', () {
      final s = _session(
        cookDay: 0,
        covers: [_meal(0, 'Dinner', 2), _meal(6, 'Dinner', 2)],
      );
      final spec = CookTimelineSpec.of(s);
      expect(spec.freshTo, 6);
      expect(spec.frozenTo, 6);
      expect(spec.hasGone, isFalse);
    });
  });

  group('stripDays', () {
    const none = WeekStripFill.none;
    const cooked = WeekStripFill.cooked;
    const keeps = WeekStripFill.keeps;
    const frozen = WeekStripFill.frozen;
    const gone = WeekStripFill.gone;
    List<WeekStripFill> fills(List<WeekStripDay> days) => [
      for (final d in days) d.fill,
    ];

    test('a batch not cooked yet keeps only until the dish’s next cook; a '
        'cooked one keeps what it keeps', () {
      // A Sunday week: Cook Fri (5) keeps 3, beside a pot cooked Sat (6).
      final fri = _session(
        cookDay: 5,
        keeps: 3,
        covers: [_meal(5, 'Breakfast', 2)],
      );
      final sat = _session(
        cookDay: 6,
        keeps: 3,
        covers: [_meal(6, 'Dinner', 2)],
      );
      final specs = timelinesOf([fri, sat]);
      expect(fills(specs.first.stripDays()), [
        none,
        none,
        none,
        none,
        none,
        cooked,
        none,
      ]);
      // Cooked Monday, ticked: its leftovers really keep past Wednesday's
      // fresh cook.
      final mon = _session(
        cookDay: 0,
        keeps: 3,
        covers: [
          const CoveredMeal(
            dayOfWeek: 0,
            mealSlot: 'Dinner',
            portions: 2,
            eatenPortions: 2,
          ),
        ],
      );
      final wed = _session(
        cookDay: 2,
        keeps: 3,
        covers: [_meal(2, 'Dinner', 2)],
      );
      expect(fills(timelinesOf([mon, wed]).first.stripDays()), [
        cooked,
        keeps,
        keeps,
        keeps,
        gone,
        gone,
        gone,
      ]);
    });
    List<int> where(List<WeekStripDay> days, bool Function(WeekStripDay) f) => [
      for (final (i, d) in days.indexed)
        if (f(d)) i,
    ];

    test('the cook day is solid, the window keeps, the rest is hatched', () {
      // Cook Mon(0), keeps 3 → Tue..Thu keep, Fri..Sun past the window.
      final s = _session(
        cookDay: 0,
        keeps: 3,
        covers: [_meal(0, 'Dinner', 2), _meal(3, 'Dinner', 2)],
      );
      final days = CookTimelineSpec.of(s).stripDays();
      expect(fills(days), [cooked, keeps, keeps, keeps, gone, gone, gone]);
      expect(where(days, (d) => d.eats), [0, 3]);
      expect(where(days, (d) => d.thisMeal), isEmpty);
    });

    test('a frozen meal is its own blue day, with nothing hatched', () {
      // Cook Tue(1), keeps 2 → Wed, Thu keep; Sat(5) from the freezer.
      final s = _session(
        cookDay: 1,
        keeps: 2,
        freezable: true,
        covers: [_meal(1, 'Dinner', 2), _meal(5, 'Dinner', 2)],
      );
      final days = CookTimelineSpec.of(s).stripDays(thisMeal: 5);
      expect(fills(days), [none, cooked, keeps, keeps, none, frozen, none]);
      expect(where(days, (d) => d.eats), [1, 5]);
      expect(where(days, (d) => d.thisMeal), [5]);
    });

    test("a window reaching the week's end has no hatch", () {
      final s = _session(cookDay: 4, keeps: 3, covers: [_meal(4, 'D', 2)]);
      expect(fills(CookTimelineSpec.of(s).stripDays()), [
        none,
        none,
        none,
        none,
        cooked,
        keeps,
        keeps,
      ]);
    });

    test('an unknown shelf life keeps to the last meal and no further', () {
      final s = _session(
        cookDay: 1,
        covers: [_meal(1, 'Dinner', 2), _meal(3, 'Dinner', 2)],
      );
      expect(fills(CookTimelineSpec.of(s).stripDays()), [
        none,
        cooked,
        keeps,
        keeps,
        none,
        none,
        none,
      ]);
    });

    test('eats replaces the covered days as the dots', () {
      final s = _session(
        cookDay: 0,
        keeps: 4,
        covers: [_meal(0, 'Dinner', 2), _meal(2, 'Dinner', 2)],
      );
      final days = CookTimelineSpec.of(s).stripDays(thisMeal: 2, eats: [0]);
      expect(where(days, (d) => d.eats), [0]);
      expect(where(days, (d) => d.thisMeal), [2]);
    });

    test("a split dish merges into one row, a cook on each batch's day", () {
      // Two batches: Mon (keeps 1) and Sat (keeps 1).
      final first = _session(cookDay: 0, keeps: 1, covers: [_meal(0, 'D', 2)]);
      final second = _session(cookDay: 5, keeps: 1, covers: [_meal(5, 'D', 2)]);
      final days = stripDaysOfAll([first, second]);
      // Saturday's cook beats the first batch's hatch.
      expect(fills(days), [cooked, keeps, gone, gone, gone, cooked, keeps]);
      expect(where(days, (d) => d.eats), [0, 5]);
      expect(fills(cookDaysOnly(days)), [
        cooked,
        none,
        none,
        none,
        none,
        cooked,
        none,
      ]);
    });
  });

  group('cookTrackDays', () {
    test('the cook day takes the tick, the band runs the window, and an eaten '
        'day inside it is a plain dot', () {
      // Cook Tue(1), keeps 3 → the band runs Tue→Fri; Thu is eaten inside it.
      final s = _session(
        cookDay: 1,
        keeps: 3,
        covers: [_meal(1, 'Dinner', 2), _meal(3, 'Dinner', 2)],
      );
      final days = cookTrackDays([(s, '×2')]);
      expect(days[1].cookScale, '×2');
      expect(days[1].dot, CookTrackDot.none);
      expect(
        [for (final d in days) d.keeps],
        [false, true, true, true, true, false, false],
      );
      expect(days[3].dot, CookTrackDot.eaten);
    });

    test('a day past the keep window is the amber one', () {
      // Cook Tue(1), keeps 3, Saturday from the freezer.
      final s = _session(
        cookDay: 1,
        keeps: 3,
        freezable: true,
        covers: [_meal(1, 'Dinner', 2), _meal(5, 'Dinner', 2)],
      );
      final days = cookTrackDays([(s, '×2')]);
      expect(days[5].dot, CookTrackDot.pastWindow);
      expect(days[5].keeps, isFalse);
      expect(days[4].keeps, isTrue);
    });

    test('unknown shelf life marks nothing past a window it does not have', () {
      final s = _session(
        cookDay: 0,
        covers: [_meal(0, 'Dinner', 2), _meal(6, 'Dinner', 2)],
      );
      final days = cookTrackDays([(s, '×2')]);
      expect(days[6].dot, CookTrackDot.eaten);
      expect([for (final d in days) d.keeps], everyElement(isTrue));
    });

    test('two sessions of one recipe fill one track, each its own tick', () {
      final first = _session(cookDay: 0, keeps: 1, covers: [_meal(0, 'D', 2)]);
      final second = _session(cookDay: 5, keeps: 1, covers: [_meal(5, 'D', 2)]);
      final days = cookTrackDays([(first, '×1'), (second, '×1')]);
      expect(
        [for (final d in days) d.cookScale],
        ['×1', null, null, null, null, '×1', null],
      );
      expect(
        [for (final d in days) d.keeps],
        [true, true, false, false, false, true, true],
      );
    });
  });

  test('a component session covers plans, not portions', () {
    const session = CookSession(
      recipeId: 'aioli',
      recipeTitle: 'Romesco Aioli',
      servingsBase: 4,
      cookDay: 5,
      demands: [
        ComponentDemand(
          parentRecipeId: 'sliders',
          parentTitle: 'Sausage Sliders',
          cookDay: 5,
          batches: 0.25,
        ),
      ],
    );
    expect(coversLine(session, WeekShape.monday), 'covers Sausage Sliders');
  });

  group('the component card', () {
    const session = CookSession(
      recipeId: 'aioli',
      recipeTitle: 'Romesco Aioli',
      servingsBase: 4,
      cookDay: 5,
      keepsForDays: 5,
      demands: [
        ComponentDemand(
          parentRecipeId: 'sliders',
          parentTitle: 'Sausage Sliders',
          cookDay: 5,
          batches: 0.25,
        ),
      ],
    );

    test('the title names the plans it answers', () {
      expect(
        componentCardTitle('Romesco Aioli', const ['Sausage Sliders']),
        'Romesco Aioli · for Sausage Sliders',
      );
    });

    test('the scale is in batches, never portions', () {
      expect(componentScaleLabel(session), '×¼ batch');
    });

    test('it is cooked BY the demanding day, not on one of its own', () {
      expect(componentWhenLabel(const [5], WeekShape.monday), 'Cook by Sat');
      expect(
        componentWhenLabel(const [5, 2, 5], WeekShape.monday),
        'Cook by Wed + Sat',
      );
    });

    test('the covers line closes with the batch arithmetic', () {
      expect(
        componentCoversLine(
          session,
          WeekShape.monday,
          denomination: (qty: 1, unit: cup),
        ),
        'covers Sausage Sliders · cook Sat · makes 1 cup, you need ¼',
      );
    });

    test('with no yield to quote, the clause is dropped, not guessed', () {
      expect(
        componentCoversLine(session, WeekShape.monday),
        'covers Sausage Sliders · cook Sat',
      );
    });

    test('the summary is the shelf life alone', () {
      const recipe = RecipeCookPlan(
        recipeId: 'aioli',
        title: 'Romesco Aioli',
        servingsBase: 4,
        keepsForDays: 5,
      );
      expect(componentSummaryLine(recipe), 'keeps 5 d');
      expect(
        componentSummaryLine(recipe.copyWith(keepsForDays: null)),
        isEmpty,
      );
    });

    test('a demand said in the recipe’s own word shows its work', () {
      // The card's reader is holding the parent recipe and looking for the word
      // they wrote in it, so the line reads in that order — and the middle
      // step, what a blob IS, is printed rather than elided.
      const said = CookSession(
        recipeId: 'aioli',
        recipeTitle: 'Romesco Aioli',
        servingsBase: 4,
        cookDay: 5,
        demands: [
          ComponentDemand(
            parentRecipeId: 'sliders',
            parentTitle: 'Sausage Sliders',
            cookDay: 5,
            batches: 0.15,
            quantity: 3,
            measure: RecipeMeasure(
              id: 'm-blob',
              recipeId: 'aioli',
              label: 'blob',
              amount: 15,
              unit: g,
            ),
          ),
        ],
      );
      expect(SessionSpeech.of(said, WeekShape.monday).words, [
        '3 blob → 45 g → 0.15 of a batch',
      ]);
    });

    test('a demand said in a catalog unit adds no such line — the card’s own '
        'scale already says the whole of it', () {
      expect(SessionSpeech.of(session, WeekShape.monday).words, isEmpty);
    });
  });

  group('the gap card', () {
    ComponentGap gap(
      UnresolvedComponentAmount reason, {
      double? quantity = 0.25,
      Unit unit = cup,
    }) => ComponentGap(
      recipeId: 'aioli',
      title: 'Romesco Aioli',
      reason: reason,
      demandedBy: [
        ComponentDemandSource(
          recipeId: 'sliders',
          title: 'Sausage Sliders',
          cookDay: 5,
          lineId: 'li-sliders-aioli',
          quantity: quantity,
          unit: unit,
        ),
      ],
    );

    test('a missing yield is named, and its button opens the sub-recipe at '
        'MAKES', () {
      final missing = gap(const ComponentYieldMissing());
      expect(gapSummaryLine(missing), 'yield not set');
      expect(
        gapHeadline(missing),
        'Romesco Aioli doesn’t say how much it makes',
      );
      expect(gapFixes(missing), [
        (label: 'Set the yield', location: '/recipes/aioli/edit?focus=makes'),
      ]);
      // Frame (f) verbatim: the one number a gap CAN state is what the line
      // printed.
      expect(
        gapCoversLine(missing, WeekShape.monday),
        'covers Sausage Sliders · cook Sat · the line asks for ¼ cup',
      );
    });

    test('the quoted amount is the printed one, in the line’s own unit', () {
      expect(
        gapCoversLine(
          gap(const ComponentYieldMissing(), quantity: 8, unit: pieces),
          WeekShape.monday,
        ),
        // A count prints bare, the way the recipe page says it.
        'covers Sausage Sliders · cook Sat · the line asks for 8',
      );
      expect(
        gapCoversLine(
          gap(const ComponentYieldMissing(), quantity: 2, unit: tbsp),
          WeekShape.monday,
        ),
        'covers Sausage Sliders · cook Sat · the line asks for 2 tbsp',
      );
    });

    test('a numberless line drops the clause rather than filling it', () {
      expect(
        gapCoversLine(
          gap(const ComponentAmountMissing(), quantity: null),
          WeekShape.monday,
        ),
        'covers Sausage Sliders · cook Sat',
      );
    });

    test('two demanding parents each name their own ask — "the line" would be '
        'ambiguous', () {
      const shared = ComponentGap(
        recipeId: 'aioli',
        title: 'Romesco Aioli',
        reason: ComponentYieldMissing(),
        demandedBy: [
          ComponentDemandSource(
            recipeId: 'sliders',
            title: 'Sausage Sliders',
            cookDay: 5,
            lineId: 'li-sliders-aioli',
            quantity: 0.25,
            unit: cup,
          ),
          ComponentDemandSource(
            recipeId: 'toasts',
            title: 'Romesco Toasts',
            cookDay: 6,
            lineId: 'li-toasts-aioli',
            quantity: 1,
            unit: batches,
          ),
        ],
      );
      expect(
        gapCoversLine(shared, WeekShape.monday),
        'covers Sausage Sliders + Romesco Toasts · cook Sat + Sun · '
        'Sausage Sliders asks for ¼ cup · Romesco Toasts asks for 1 batch',
      );
    });

    test('a family mismatch is fixed on the yield too', () {
      final mismatch = gap(
        const ComponentFamilyMismatch(
          lineFamily: UnitFamily.volume,
          yieldFamilies: [UnitFamily.mass],
        ),
      );
      expect(gapFixes(mismatch), [
        (label: 'Set the yield', location: '/recipes/aioli/edit?focus=makes'),
      ]);
    });

    test('an amount, a gone measure or a cycle is fixed on the parent line, '
        'opened at that line', () {
      for (final reason in const <UnresolvedComponentAmount>[
        ComponentAmountMissing(),
        ComponentMeasureMissing('m-gone'),
        ComponentCycle(),
      ]) {
        expect(gapFixes(gap(reason)), [
          (
            label: 'Fix the line in Sausage Sliders',
            location: '/recipes/sliders/edit?line=li-sliders-aioli',
          ),
        ]);
      }
      expect(
        gapHeadline(gap(const ComponentCycle())),
        'Romesco Aioli is used inside itself',
      );
    });

    test('two demanding parents get a button each', () {
      const shared = ComponentGap(
        recipeId: 'aioli',
        title: 'Romesco Aioli',
        reason: ComponentAmountMissing(),
        demandedBy: [
          ComponentDemandSource(
            recipeId: 'sliders',
            title: 'Sausage Sliders',
            cookDay: 5,
            lineId: 'li-sliders-aioli',
          ),
          ComponentDemandSource(
            recipeId: 'toasts',
            title: 'Romesco Toasts',
            cookDay: 6,
            lineId: 'li-toasts-aioli',
          ),
        ],
      );
      expect(gapFixes(shared), [
        (
          label: 'Fix the line in Sausage Sliders',
          location: '/recipes/sliders/edit?line=li-sliders-aioli',
        ),
        (
          label: 'Fix the line in Romesco Toasts',
          location: '/recipes/toasts/edit?line=li-toasts-aioli',
        ),
      ]);
    });

    test('below depth one the button opens the recipe that holds the line, '
        'once however many planned recipes reach it', () {
      const deep = ComponentGap(
        recipeId: 'aioli',
        title: 'Romesco Aioli',
        reason: ComponentMeasureMissing('m-gone'),
        demandedBy: [
          ComponentDemandSource(
            recipeId: 'sliders',
            title: 'Sausage Sliders',
            cookDay: 5,
            lineId: 'li-sauce-aioli',
            viaRecipeId: 'sauce',
            via: 'Burger Sauce',
          ),
          ComponentDemandSource(
            recipeId: 'toasts',
            title: 'Romesco Toasts',
            cookDay: 6,
            lineId: 'li-sauce-aioli',
            viaRecipeId: 'sauce',
            via: 'Burger Sauce',
          ),
        ],
      );
      expect(gapFixes(deep), [
        (
          label: 'Fix the line in Burger Sauce',
          location: '/recipes/sauce/edit?line=li-sauce-aioli',
        ),
      ]);
    });

    test('no gap copy ever offers a scale', () {
      for (final reason in const <UnresolvedComponentAmount>[
        ComponentAmountMissing(),
        ComponentYieldMissing(),
        ComponentCycle(),
      ]) {
        expect(gapHeadline(gap(reason)), isNot(contains('×')));
      }
    });
  });

  group("formatCookCount (the Cook tab's menu row, in its own words)", () {
    test('counts cook sessions, never meals', () {
      expect(formatCookCount(0), 'nothing to cook');
      expect(formatCookCount(1), '1 cook');
      expect(formatCookCount(2), '2 cooks');
    });
  });

  group('cookTitleServings', () {
    CookSession session({
      double? servingsBase = 2,
      List<CoveredMeal> covers = const [],
      bool wholeBatch = false,
      List<ComponentDemand> demands = const [],
    }) => CookSession(
      recipeId: 'r1',
      recipeTitle: 'Curry',
      servingsBase: servingsBase,
      cookDay: 0,
      covers: covers,
      wholeBatch: wholeBatch,
      demands: demands,
    );
    CoveredMeal meal(int day, double portions, {double eaten = 0}) =>
        CoveredMeal(
          dayOfWeek: day,
          mealSlot: 'Dinner',
          portions: portions,
          eatenPortions: eaten,
        );

    test('is the batch’s portions, whole when the cook chose the whole '
        'batch', () {
      final covers = [meal(0, 1), meal(2, 2)];
      expect(cookTitleServings([session(covers: covers)]), 3);
      expect(cookTitleServings([session(covers: covers, wholeBatch: true)]), 4);
    });

    test('of a split, the first batch not cooked yet, else the last', () {
      final cooked = session(covers: [meal(0, 2, eaten: 2)]);
      final next = session(covers: [meal(4, 3)]);
      final later = session(covers: [meal(6, 5)]);
      expect(cookTitleServings([cooked, next, later]), 3);
      expect(
        cookTitleServings([
          cooked,
          session(covers: [meal(4, 3, eaten: 1)]),
        ]),
        3,
      );
      expect(cookTitleServings(const []), isNull);
    });

    test('a component batch opens at its batches of the recipe', () {
      const demand = ComponentDemand(
        parentRecipeId: 'p',
        parentTitle: 'Sliders',
        cookDay: 0,
        batches: 1.5,
      );
      expect(
        cookTitleServings([
          session(servingsBase: 4, demands: [demand]),
        ]),
        6,
      );
      // One that says no servings is opened at the batches themselves.
      final spice = [
        session(servingsBase: null, demands: [demand]),
      ];
      expect(cookTitleServings(spice), isNull);
      expect(cookTitleBatches(spice), 1.5);
      expect(
        cookTitleBatches([
          session(servingsBase: 4, demands: [demand]),
        ]),
        isNull,
      );
      expect(cookTitleBatches(const []), isNull);
    });
  });
}
