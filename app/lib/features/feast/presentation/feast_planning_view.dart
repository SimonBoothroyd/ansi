/// Planning a feast: the kitchen the first time, the recipes gone through,
/// the timings worked out with Claude's questions as sheets, and how it
/// ends: Planned, Not quite there, That took too long, or Couldn't plan the
/// feast. Fine to leave at any point; coming back carries on.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/text/curl_quotes.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/describe_failure.dart';
import '../../../shared/guarded_navigation.dart';
import '../domain/feast.dart';
import '../domain/feast_collation.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_spend.dart';
import 'feast_kitchen_form.dart';
import 'feast_planning_controller.dart';
import 'feast_question_sheet.dart';
import 'feast_week_row.dart';

class FeastPlanningView extends HookConsumerWidget {
  const FeastPlanningView({required this.feastId, super.key});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = feastPlanningControllerProvider(feastId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final sheetUp = useRef(false);

    useEffect(() {
      unawaited(controller.begin());
      return null;
    }, const []);

    void leave() => ansiBack(context, home: '/week');

    Future<void> showKitchen() async {
      sheetUp.value = true;
      final saved = await showAnsiSheet<bool>(
        context: context,
        builder: (sheet) => AnsiSheetShell(
          dismiss: AnsiSheetDismiss.none,
          scrollable: true,
          centerTitle: false,
          children: [
            FirstKitchenSheet(
              onLater: () => Navigator.of(sheet).pop(false),
              onSave: (k) {
                Navigator.of(sheet).pop(true);
                unawaited(controller.kitchenSaved(k));
              },
            ),
          ],
        ),
      );
      sheetUp.value = false;
      if (saved != true && context.mounted) leave();
    }

    Future<void> showQuestion(FeastQuestion question) async {
      sheetUp.value = true;
      final answer = await showFeastQuestionSheet(context, question);
      sheetUp.value = false;
      if (answer != null) {
        unawaited(controller.answer(answer));
      } else if (context.mounted) {
        // Later: everything is kept, and the feast's title carries on.
        leave();
      }
    }

    ref.listen(provider, (previous, next) {
      if (sheetUp.value) return;
      switch (next) {
        case FeastPlanningKitchen():
          unawaited(showKitchen());
        case FeastPlanningTimings(:final question?):
          unawaited(showQuestion(question));
        default:
          break;
      }
    });

    final feast = _feastOf(state);
    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(feast?.name ?? 'Feast', style: ansiHeaderTitle()),
        prefixes: [FHeaderAction.back(onPress: leave)],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: switch (state) {
          FeastPlanningOpening() || FeastPlanningKitchen() => const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Center(child: FCircularProgress()),
          ),
          FeastPlanningGone() => _Ending(
            heading: 'This feast isn’t on the Week any more.',
            body: 'It was taken off, here or on another phone.',
            actions: [
              FButton(onPress: leave, child: const Text('Back to the Week')),
            ],
          ),
          FeastPlanningElsewhere(:final who) => _Ending(
            heading:
                'Being planned on ${who == null ? 'another' : '$who’s'} '
                'phone',
            body:
                'Planning carries on there. Start over here and this phone '
                'plans it instead.',
            actions: [
              FButton(
                key: const ValueKey('feast-start-over-here'),
                onPress: () => unawaited(controller.begin(here: true)),
                child: const Text('Start over here'),
              ),
            ],
          ),
          FeastPlanningRecipes(:final rows) => _RecipesBody(rows: rows),
          FeastPlanningTimings() => _TimingsBody(state: state),
          FeastPlanningReady() => _ReadyBody(state: state, feastId: feastId),
          FeastPlanningNotQuite() => _NotQuiteBody(
            state: state,
            controller: controller,
          ),
          FeastPlanningTooLong(:final body, :final error) => _Ending(
            heading: 'That took too long.',
            body: body,
            actions: _retry(controller, error),
          ),
          FeastPlanningFailed(:final message, :final error) => _Ending(
            heading: 'Couldn’t plan the feast.',
            body: message,
            actions: _retry(controller, error),
          ),
        },
      ),
    );
  }

  static List<Widget> _retry(
    FeastPlanningController controller,
    Object error,
  ) => [
    FButton(
      key: const ValueKey('feast-try-again'),
      onPress: () => unawaited(controller.tryAgain()),
      child: const Text('Try again'),
    ),
    FButton(
      variant: FButtonVariant.ghost,
      onPress: () =>
          Clipboard.setData(ClipboardData(text: failureDetails(error))),
      child: const Text('Copy details'),
    ),
  ];

  static Feast? _feastOf(FeastPlanningState s) => switch (s) {
    FeastPlanningKitchen(:final feast) => feast,
    FeastPlanningElsewhere(:final feast) => feast,
    FeastPlanningRecipes(:final feast) => feast,
    FeastPlanningTimings(:final inputs) => inputs.feast,
    FeastPlanningReady(:final inputs) => inputs.feast,
    FeastPlanningNotQuite(:final inputs) => inputs.feast,
    FeastPlanningTooLong(:final feast) => feast,
    FeastPlanningFailed(:final feast) => feast,
    FeastPlanningOpening() || FeastPlanningGone() => null,
  };
}

/// `0:31`, `3:52`.
String feastElapsed(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

const _small = [
  'no',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
];

/// `Five dishes`, `one oven`: small numbers in words.
String feastCount(int n, String one, String many, {bool capital = false}) {
  final number = n < _small.length ? _small[n] : '$n';
  final said = '$number ${n == 1 ? one : many}';
  return capital ? '${said[0].toUpperCase()}${said.substring(1)}' : said;
}

/// `Ada and Mum`, `Ada, Jun and Mum`.
String feastNames(List<String> names) => switch (names.length) {
  0 => 'nobody',
  1 => names.single,
  _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
};

/// The words a topic heads its question and its answer with.
String feastTopicLabel(String topic) => switch (topic) {
  'oven' => 'The oven',
  'timing' => 'The timing',
  'hands' => 'Hands',
  _ => 'Your answer',
};

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.eyebrow = 'Planning'});

  final String text;
  final String eyebrow;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        eyebrow.toUpperCase(),
        style: ansiMono(size: 10, color: AnsiColors.muted, letterSpacing: 1.5),
      ),
      const SizedBox(height: 4),
      Text(text, style: ansiSerif(size: AnsiType.title)),
    ],
  );
}

/// One checklist row: a tick when done, a spinner while going, a dot for not
/// yet, and a clock only where there's a real one.
class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.mark, this.trailing});

  final String label;
  final Widget mark;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        SizedBox(width: 22, child: Center(child: mark)),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: ansiSans(size: 15))),
        if (trailing != null)
          Text(trailing!, style: ansiMono(size: 11.5, color: AnsiColors.muted)),
      ],
    ),
  );
}

const _tick = Icon(FLucideIcons.check, size: 16, color: AnsiColors.herb);
const _dot = Icon(FLucideIcons.dot, size: 16, color: AnsiColors.muted);
const _spin = SizedBox(width: 14, height: 14, child: FCircularProgress());
const _cross = Icon(FLucideIcons.x, size: 15, color: AnsiColors.gone);

class _RecipesBody extends StatelessWidget {
  const _RecipesBody({required this.rows});

  final List<FeastDishRow> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Heading('Going through the recipes'),
      const SizedBox(height: 14),
      for (final r in rows)
        _CheckRow(
          label: r.title,
          mark: switch (r.progress) {
            FeastDishProgress.done || FeastDishProgress.doneBefore => _tick,
            FeastDishProgress.going => _spin,
            FeastDishProgress.waiting => _dot,
            FeastDishProgress.failed => _cross,
          },
          trailing: switch (r.progress) {
            FeastDishProgress.doneBefore => 'done last time',
            FeastDishProgress.done when r.took != null => feastElapsed(r.took!),
            _ => null,
          },
        ),
      const _CheckRow(label: 'The timings', mark: _dot),
      const SizedBox(height: 18),
      Text(
        'Fine to leave this screen. Come back and it carries on.',
        style: ansiMono(size: 11, color: AnsiColors.muted),
      ),
    ],
  );
}

/// A clock that counts up from [since], a second at a time.
class _CountUp extends HookWidget {
  const _CountUp({required this.since});

  final DateTime since;

  @override
  Widget build(BuildContext context) {
    final now = useState(DateTime.now());
    useEffect(() {
      final timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => now.value = DateTime.now(),
      );
      return timer.cancel;
    }, [since]);
    final elapsed = now.value.difference(since);
    return Text(
      feastElapsed(elapsed.isNegative ? Duration.zero : elapsed),
      style: ansiMono(size: 22, weight: FontWeight.w600),
    );
  }
}

class _SaidRow extends StatelessWidget {
  const _SaidRow(this.label, this.value, {this.note});

  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          // Wide enough that `Start prepping` and `Oven on, 200°` stay on
          // one line beside their times.
          width: 108,
          child: Text(
            label,
            style: ansiMono(size: 11, color: AnsiColors.muted),
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: value,
              children: [
                if (note != null)
                  TextSpan(
                    text: ' · $note',
                    style: ansiMono(size: 11, color: AnsiColors.muted),
                  ),
              ],
            ),
            style: ansiSans(size: 14),
          ),
        ),
      ],
    ),
  );
}

class _TimingsBody extends StatelessWidget {
  const _TimingsBody({required this.state});

  final FeastPlanningTimings state;

  @override
  Widget build(BuildContext context) {
    final inputs = state.inputs;
    final dishes = inputs.payloads.length;
    final ovens = inputs.kitchen.ovens.length;
    final cooks = inputs.cooks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Working out the timings'),
        const SizedBox(height: 10),
        _CheckRow(
          label: '$dishes ${dishes == 1 ? 'recipe' : 'recipes'}',
          mark: _tick,
          trailing: state.recipesTook == null
              ? null
              : feastElapsed(state.recipesTook!),
        ),
        const SizedBox(height: 14),
        Text(
          '${feastCount(dishes, 'dish', 'dishes', capital: true)}, '
          '${feastCount(ovens, 'oven', 'ovens')}, '
          '${feastCount(cooks, 'cook', 'cooks')}. '
          'This takes 2 to 5 minutes.',
          style: ansiSans(size: 14, color: AnsiColors.muted),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _spin,
            const SizedBox(width: 12),
            _CountUp(since: state.since),
          ],
        ),
        const SizedBox(height: 16),
        _SaidRow('Eat at', feastTimeLabel(inputs.feast.eatAt)),
        _SaidRow('Cooks', feastNames([for (final c in inputs.cooks) c.name])),
        _SaidRow('Kitchen', inputs.kitchen.describe()),
        for (final a in state.answers)
          _SaidRow(feastTopicLabel(a.topic), a.answer, note: 'you chose'),
        const SizedBox(height: 18),
        Text(
          'Fine to leave. Your answers are saved on this phone.',
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
      ],
    );
  }
}

/// The plan's day in a few lines: when prepping starts, the first pan, the
/// oven, each cook's jobs, and when you eat.
List<(String, String)> feastYourDay(
  Map<String, Object?> planJson,
  FeastPlanInputs inputs,
) {
  final FeastPlan plan;
  try {
    plan = FeastPlan.fromJson(planJson);
  } on FormatException {
    return const [];
  }
  final tasks = [...plan.tasks]..sort((a, b) => a.start.compareTo(b.start));
  if (tasks.isEmpty) return const [];
  final pan = tasks.where((t) => t.station is HobStation).firstOrNull;
  final oven = tasks.where((t) => t.station is OvenStation).firstOrNull;
  return [
    ('Start prepping', feastTimeLabel(tasks.first.start)),
    if (pan != null) ('First pan on', feastTimeLabel(pan.start)),
    if (oven != null)
      (
        'Oven on, ${(oven.station! as OvenStation).tempC}°',
        feastTimeLabel(oven.start),
      ),
    for (final c in inputs.cooks)
      (c.name, _jobs(tasks.where((t) => t.cook == c.id).length)),
    ('Eat', feastTimeLabel(inputs.feast.eatAt)),
  ];
}

/// `1 job`, `14 jobs`.
String _jobs(int n) => '$n ${n == 1 ? 'job' : 'jobs'}';

class _ReadyBody extends StatelessWidget {
  const _ReadyBody({required this.state, required this.feastId});

  final FeastPlanningReady state;
  final String feastId;

  @override
  Widget build(BuildContext context) {
    final inputs = state.inputs;
    final dishes = inputs.payloads.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Planned', eyebrow: 'Feast'),
        const SizedBox(height: 10),
        _CheckRow(
          label: '$dishes ${dishes == 1 ? 'recipe' : 'recipes'}',
          mark: _tick,
          trailing: state.recipesTook == null
              ? null
              : feastElapsed(state.recipesTook!),
        ),
        // Each question was a clash the cook settled by answering it.
        if (state.sorted > 0)
          _CheckRow(
            label:
                '${state.sorted} '
                '${state.sorted == 1 ? 'question' : 'questions'}, answered',
            mark: _tick,
          ),
        // What *Use it as it is* left in the plan, said as plainly as the
        // amber mark beside it.
        if (state.kept > 0)
          _CheckRow(
            label: state.kept == 1
                ? '1 thing still doesn’t fit'
                : '${state.kept} things still don’t fit',
            mark: const Icon(
              FLucideIcons.triangleAlert,
              size: 15,
              color: AnsiColors.aging,
            ),
          ),
        _CheckRow(
          label: state.kept > 0 ? 'The timings' : 'The timings, checked',
          mark: _tick,
          trailing: state.timingsTook == null
              ? null
              : feastElapsed(state.timingsTook!),
        ),
        const SizedBox(height: 16),
        Text('Your day', style: ansiSerif(size: AnsiType.row)),
        const SizedBox(height: 6),
        for (final (label, value) in feastYourDay(state.plan, inputs))
          _SaidRow(label, value),
        const SizedBox(height: 18),
        FButton(
          key: const ValueKey('feast-see-plan'),
          onPress: () => context.pushOnce(feastPlanRoute(feastId)),
          child: const Text('See the plan'),
        ),
        const SizedBox(height: 10),
        Text(
          '${formatFeastSpend(state.spentUsd)} on your Claude key',
          textAlign: TextAlign.center,
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
      ],
    );
  }
}

class _NotQuiteBody extends StatelessWidget {
  const _NotQuiteBody({required this.state, required this.controller});

  final FeastPlanningNotQuite state;
  final FeastPlanningController controller;

  @override
  Widget build(BuildContext context) {
    final still = feastCount(
      state.clashes.length,
      'thing still clashes',
      'things still clash',
      capital: true,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Not quite there', eyebrow: 'Feast'),
        const SizedBox(height: 10),
        Text(
          'Claude stopped before everything fit. Here’s its best go. '
          '$still:',
          style: ansiSans(size: 14),
        ),
        const SizedBox(height: 8),
        for (final c in state.clashes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AnsiColors.caution,
                border: Border.all(color: AnsiColors.cautionLine),
                borderRadius: BorderRadius.circular(AnsiRadii.box),
              ),
              child: Text(
                curlQuotes(c),
                style: ansiSans(size: 13.5, color: AnsiColors.cautionInk),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Text(
          'Spent so far: ${formatFeastSpend(state.spentUsd)} on your Claude '
          'key',
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
        const SizedBox(height: 16),
        if (state.canKeepPlanning) ...[
          FButton(
            key: const ValueKey('feast-keep-planning'),
            onPress: () => unawaited(controller.keepPlanning()),
            child: const Text('Keep planning'),
          ),
          const _Under('Claude carries on from here, with as much room again.'),
        ],
        FButton(
          key: const ValueKey('feast-start-over'),
          variant: FButtonVariant.outline,
          onPress: () => unawaited(controller.startAgain()),
          child: const Text('Start over'),
        ),
        const _Under(
          'Throws this away and starts from the beginning. Your recipes '
          'don’t need going through again.',
        ),
        FButton(
          key: const ValueKey('feast-use-as-is'),
          variant: FButtonVariant.ghost,
          onPress: () => unawaited(controller.useAsItIs()),
          child: const Text('Use it as it is'),
        ),
      ],
    );
  }
}

class _Under extends StatelessWidget {
  const _Under(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 4, 2, 12),
    child: Text(text, style: ansiMono(size: 10.5, color: AnsiColors.muted)),
  );
}

/// The shared error screen's shape: one heading, the reason, the actions.
class _Ending extends StatelessWidget {
  const _Ending({
    required this.heading,
    required this.body,
    required this.actions,
  });

  final String heading;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 40),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          heading,
          textAlign: TextAlign.center,
          style: ansiSerif(size: AnsiType.heading),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: ansiMono(size: 11.5, color: AnsiColors.muted),
        ),
        const SizedBox(height: 16),
        for (final a in actions)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: a),
      ],
    ),
  );
}
