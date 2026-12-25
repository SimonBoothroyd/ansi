/// The plan as what a cook does, in order: the steps the page lists, the Now
/// card names and the foot counts down to. Pure Dart.
///
/// Anything that cooks in a place is **two** steps, putting it in and taking
/// it out, each at its own time: the timer waits at the step where the cook
/// will want it, and nobody has to wonder whether to tick a roast as it goes
/// in or as it comes out. When the next job is in the same place straight
/// after (the fat heats, then the batter goes in), that job is the end of the
/// first: one step, one tap. Everything else is one step.
library;

import 'package:meta/meta.dart';

import 'feast_live.dart';
import 'feast_plan.dart';

enum FeastStepKind {
  /// A job for hands: ticked when it is done.
  hands,

  /// A job for hands on a recipe timer (*Fry the onions, 8 min*): started,
  /// then done, on the one row, since the cook stands there throughout.
  timed,

  /// Putting something in the oven or on the hob, which starts its timer.
  putIn,

  /// Taking it out again, at the end of its time.
  takeOut,

  /// Something that waits by itself with no place: a rest, a chill.
  wait,

  /// The oven coming on: it has no way out.
  warmUp,
}

@immutable
class FeastStep {
  const FeastStep({
    required this.kind,
    required this.task,
    required this.at,
    required this.words,
    required this.does,
    this.under,
    this.before,
  });

  final FeastStepKind kind;
  final FeastTask task;

  /// Minutes since the feast day's midnight.
  final int at;

  /// What the cook reads.
  final String words;

  /// The task's own words, under [words] that do not name what they are
  /// about; null when they do.
  final String? under;

  /// [words] where [under] is not shown beneath them: *Take it out of the
  /// oven: Tins heating*, so no line says *it* of nothing.
  String get said => under == null ? words : '$words: $under';

  /// The button that does it: *It's in*, *It's out*, *Start*, *Done*.
  final String does;

  /// What cooks or heats in this step's place until it: its timer counts
  /// down here, and doing this step ends it.
  final FeastTask? before;

  /// One per step: a task that cooks has two.
  String get id => kind == FeastStepKind.takeOut ? '${task.id}-out' : task.id;

  /// Whether this step starts its task's timer.
  bool get starts => switch (kind) {
    FeastStepKind.putIn ||
    FeastStepKind.timed ||
    FeastStepKind.wait ||
    FeastStepKind.warmUp => true,
    FeastStepKind.hands || FeastStepKind.takeOut => false,
  };
}

/// Where a step stands at a moment of the feast's day.
enum FeastStepState {
  /// Its time has not come.
  coming,

  /// It should be under way, and nobody has said so.
  due,

  /// Its timer runs.
  running,

  /// Its timer has run, and nobody has said it is out.
  timeUp,

  done,
}

/// What [step]'s button says to the kitchen.
FeastTap feastTapOf(FeastStep step, FeastKitchenNow kitchen) =>
    step.starts && !kitchen.live.isStarted(step.task.id)
    ? kitchen.starting(step.task, before: step.before)
    : kitchen.finishing(step.task);

/// What takes [step] back once it is done; null for a way in whose way out
/// is done too, which is taken back first, and for a rest that ran by itself.
FeastTap? feastUndoOf(FeastStep step, FeastKitchenNow kitchen) {
  final t = step.task;
  final ticked = kitchen.live.isTicked(t.id);
  if (step.kind == FeastStepKind.putIn && ticked) return null;
  return ticked || kitchen.live.isStarted(t.id) ? kitchen.undoing(t) : null;
}

/// The step at which [task]'s timer ends: its way out, the job that goes on
/// in its place, or its own.
FeastStep feastEndOf(FeastTask task, FeastPlan plan) {
  final steps = feastSteps(plan);
  return steps.firstWhere(
    (s) =>
        s.before?.id == task.id ||
        (s.kind == FeastStepKind.takeOut && s.task.id == task.id),
    orElse: () => steps.firstWhere((s) => s.task.id == task.id),
  );
}

/// The button that ends a timer whose end is [step]: *It's out*, *It's in* for
/// what goes in next, and *Done* for a rest or a job in the hands.
String feastEndDoes(FeastStep step) => switch (step.kind) {
  FeastStepKind.putIn || FeastStepKind.takeOut => step.does,
  _ => 'Done',
};

/// The button on [step] as it stands: a job in the hands, or a rest, that has
/// been started is then *Done*.
String feastDoesNow(FeastStep step, FeastStepState state) =>
    (state == FeastStepState.running || state == FeastStepState.timeUp) &&
        step.starts
    ? 'Done'
    : step.does;

/// What a timer counts down to, in a few words: *Nut roast out*, or the
/// plan's own where they do not name what is cooking.
String feastEndShort(FeastTask task, FeastPlan plan) {
  final end = feastEndOf(task, plan);
  if (end.kind != FeastStepKind.takeOut) return end.words;
  final thing = feastCookedThing(task.label);
  if (thing == null) return task.label;
  return '${feastThingAlone(thing)} ${_wayOut(task)}';
}

/// [thing] at the head of a line: *Nut roast* of *the nut roast*.
String feastThingAlone(String thing) {
  final bare = thing.startsWith('the ') ? thing.substring(4) : thing;
  return bare.isEmpty ? bare : bare[0].toUpperCase() + bare.substring(1);
}

String _wayOut(FeastTask t) => t.station is HobStation ? 'off' : 'out';

/// What a tap that moved dinner says of itself, up to the new time: *Nut
/// roast in 6 min late, so dinner’s at*. [lateBy] is how far past its time
/// the step was.
String feastSlipSaid(FeastStep step, {required int lateBy}) {
  if (lateBy <= 0) return 'Dinner’s now at';
  final t = step.task;
  final thing = feastCookedThing(t.label);
  final way = switch (step.kind) {
    FeastStepKind.putIn => t.station is HobStation ? 'on' : 'in',
    FeastStepKind.takeOut => _wayOut(t),
    FeastStepKind.warmUp => 'on',
    FeastStepKind.hands => 'done',
    FeastStepKind.timed || FeastStepKind.wait => 'started',
  };
  final named = step.kind == FeastStepKind.warmUp ? 'the oven' : thing;
  final said = named == null ? _capital(way) : '${feastThingAlone(named)} $way';
  return '$said $lateBy min late, so dinner’s at';
}

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

/// The stretches of at least [least] minutes with nothing to do, between one
/// step and the next: no job in the hands, nothing to put in or take out.
List<({int start, int minutes})> feastFreeStretches(
  List<FeastStep> steps, {
  required int least,
}) {
  final out = <({int start, int minutes})>[];
  int? busyTill;
  for (final s in steps) {
    if (s.kind == FeastStepKind.wait) continue;
    if (busyTill != null && s.at - busyTill >= least) {
      out.add((start: busyTill, minutes: s.at - busyTill));
    }
    final till = s.kind == FeastStepKind.hands || s.kind == FeastStepKind.timed
        ? s.task.end
        : s.at;
    if (busyTill == null || till > busyTill) busyTill = till;
  }
  return out;
}

/// How [step] stands in [kitchen].
FeastStepState feastStepState(FeastStep step, FeastKitchenNow kitchen) {
  final t = step.task;
  final live = kitchen.live;
  final started = live.isStarted(t.id);
  if (live.isTicked(t.id)) return FeastStepState.done;
  switch (step.kind) {
    case FeastStepKind.hands:
      return kitchen.now < t.start ? FeastStepState.coming : FeastStepState.due;
    case FeastStepKind.putIn:
      if (started) return FeastStepState.done;
      return kitchen.now < t.start ? FeastStepState.coming : FeastStepState.due;
    case FeastStepKind.takeOut:
      if (!started) return FeastStepState.coming;
      return kitchen.now < t.end
          ? FeastStepState.running
          : FeastStepState.timeUp;
    case FeastStepKind.timed:
    case FeastStepKind.wait:
    case FeastStepKind.warmUp:
      if (started) {
        if (kitchen.now < t.end) return FeastStepState.running;
        return step.kind == FeastStepKind.timed
            ? FeastStepState.timeUp
            : FeastStepState.done;
      }
      return kitchen.now < t.start ? FeastStepState.coming : FeastStepState.due;
  }
}

/// Every step of [plan], in the order they come. At one time, what comes out
/// is before what goes in.
List<FeastStep> feastSteps(FeastPlan plan) {
  final before = <String, FeastTask>{};
  final carriesOn = <String>{};
  for (final t in plan.tasks) {
    if (t.kind == FeastTaskKind.hands || t.station == null) continue;
    FeastTask? next;
    for (final n in plan.tasks) {
      if (n.after.contains(t.id) &&
          n.station == t.station &&
          n.start - t.end <= kFeastStaysWithin &&
          (next == null || n.start < next.start)) {
        next = n;
      }
    }
    if (next == null || before.containsKey(next.id)) continue;
    before[next.id] = t;
    carriesOn.add(t.id);
  }

  final out = <FeastStep>[];
  for (final t in plan.tasks) {
    final hob = t.station is HobStation;
    final (kind, does) = switch (t) {
      FeastTask(kind: FeastTaskKind.hands) =>
        t.rings
            ? (FeastStepKind.timed, 'Start')
            : (FeastStepKind.hands, 'Done'),
      _ when t.isWarmUp => (FeastStepKind.warmUp, 'It’s on'),
      FeastTask(station: null) => (FeastStepKind.wait, 'Start'),
      _ => (FeastStepKind.putIn, hob ? 'It’s on' : 'It’s in'),
    };
    out.add(
      FeastStep(
        kind: kind,
        task: t,
        at: t.start,
        words: t.label,
        does: does,
        before: before[t.id],
      ),
    );
    if (kind != FeastStepKind.putIn || carriesOn.contains(t.id)) continue;
    final heated = _heating.hasMatch(t.label.trim());
    final what = heated ? null : feastCookedThing(t.label);
    out.add(
      FeastStep(
        kind: FeastStepKind.takeOut,
        task: t,
        at: t.end,
        words: switch (what) {
          _ when heated => 'Ready for the next step',
          null => hob ? 'Take it off the heat' : 'Take it out of the oven',
          final it => hob ? 'Take $it off the heat' : 'Take out $it',
        },
        under: what == null ? t.label : null,
        does: heated
            ? 'Done'
            : hob
            ? 'It’s off'
            : 'It’s out',
      ),
    );
  }
  final order = {for (final (i, s) in out.indexed) s: i};
  return out..sort((a, b) {
    final at = a.at.compareTo(b.at);
    if (at != 0) return at;
    final way = (a.kind == FeastStepKind.takeOut ? 0 : 1).compareTo(
      b.kind == FeastStepKind.takeOut ? 0 : 1,
    );
    if (way != 0) return way;
    final end = a.task.end.compareTo(b.task.end);
    return end != 0 ? end : order[a]!.compareTo(order[b]!);
  });
}

/// How soon the next job in the same place has to follow for what is there
/// to have stayed put.
const kFeastStaysWithin = 5;

/// Only heating something up: nothing comes out of it.
final _heating = RegExp(
  r'^(pre-?heat|heat|warm|melt|bring)\b',
  caseSensitive: false,
);

const _cooks =
    'bake|roast|cook|grill|crisp|brown|reheat|steam|boil|simmer|fry|braise|'
    'poach|toast|finish';

/// *Bake the nut roast…*, or *Put the nut roast in…*.
final _verbFirst = RegExp(
  '^(?:$_cooks|put|get|pop|slide|place)\\s+(.+)\$',
  caseSensitive: false,
);

/// *Nut roast in at 200°, foil on*.
final _thingIn = RegExp(r'^([^,;:.]+?)\s+in\b', caseSensitive: false);

/// Where the thing cooked ends and how it is cooked begins.
final _how = RegExp(
  r'[,;(:.]|\s(?:until|till|for|at|in|on|under|over|with|without|covered|'
  'uncovered|from|to|into|back|while|gently|again|then|turning|stirring|'
  '\\d+|and\\s+(?:$_cooks|turn|baste|stir|flip|shake|toss|cover|uncover))\\b',
  caseSensitive: false,
);

/// What a cooking label is about: `the nut roast` of *Bake the nut roast,
/// covered with foil* or of *Nut roast in at 200°*. Null when it does not
/// name one thing in a few words.
String? feastCookedThing(String label) {
  final text = label.trim();
  final rest =
      _verbFirst.firstMatch(text)?.group(1) ??
      _thingIn.firstMatch(text)?.group(1);
  if (rest == null) return null;
  final cut = ' $rest'.indexOf(_how);
  final thing = (cut < 0 ? rest : ' $rest'.substring(0, cut)).trim();
  final words = thing.split(RegExp(r'\s+'));
  if (thing.isEmpty || words.length > 7) return null;
  final first = words.first;
  final rough = first.toLowerCase();
  if (const {'a', 'an', 'it', 'them', 'everything'}.contains(rough)) {
    return null;
  }
  if (rough == 'the') return 'the ${words.skip(1).join(' ')}';
  if (const {'your', 'both', 'all'}.contains(rough)) return thing;
  // A name in capitals (*BBQ beans*) keeps them.
  final name = first.length > 1 && first[1] == first[1].toUpperCase();
  return 'the ${name ? first : rough}${thing.substring(first.length)}';
}
