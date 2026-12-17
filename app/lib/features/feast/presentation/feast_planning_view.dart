/// Planning a feast: the kitchen the first time, the recipes gone through,
/// the timings worked out with Claude's questions as sheets, and how it
/// ends: Planned, Not quite there, or Couldn't plan the feast. The server
/// plans, so every phone of the home shows the same screen, and locking the
/// phone loses nothing.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/text/curl_quotes.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_server_strip.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/describe_failure.dart';
import '../../../shared/guarded_navigation.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_spend.dart';
import '../domain/home_kitchen.dart';
import 'feast_kitchen_form.dart';
import 'feast_planning_controller.dart';
import 'feast_question_sheet.dart';
import 'feast_week_row.dart';

class FeastPlanningView extends HookConsumerWidget {
  const FeastPlanningView({
    required this.feastId,
    this.intent = FeastPlanIntent.show,
    super.key,
  });

  final String feastId;

  /// What opened it: only a *Plan* tap starts anything.
  final FeastPlanIntent intent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = feastPlanningControllerProvider(feastId);
    final screen = ref.watch(provider);
    final state = screen.state;
    final controller = ref.read(provider.notifier);
    final sheetUp = useRef(false);
    final sheetContext = useRef<BuildContext?>(null);
    final asked = useRef<String?>(null);
    final closedByOther = useRef(false);

    useEffect(() {
      unawaited(controller.open(intent));
      return null;
    }, const []);
    useOnAppLifecycleStateChange((_, now) {
      if (now == AppLifecycleState.resumed) controller.resumed();
    });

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
      asked.value = question.toolUseId;
      controller.showing(question);
      final reply = await showFeastQuestionSheet(
        context,
        feastId,
        question,
        onShown: (sheet) => sheetContext.value = sheet,
      );
      sheetUp.value = false;
      sheetContext.value = null;
      asked.value = null;
      switch (reply) {
        case FeastStopPressed():
          unawaited(controller.stop());
        case null:
          // Later, or answered (here or elsewhere): everything is kept, and
          // the feast's title carries on.
          if (closedByOther.value) {
            closedByOther.value = false;
          } else if (context.mounted) {
            leave();
          }
      }
    }

    ref.listen(provider, (previous, next) {
      if (sheetUp.value) {
        // Answered, here or on another device: the sheet closes, and the
        // screen says who answered.
        final still =
            next.state is FeastPlanningTimings &&
            (next.state as FeastPlanningTimings).question?.toolUseId ==
                asked.value;
        final sheet = sheetContext.value;
        if (asked.value != null && !still && sheet != null && sheet.mounted) {
          closedByOther.value = true;
          Navigator.of(sheet).pop();
        }
        return;
      }
      if (previous?.state.runtimeType == next.state.runtimeType &&
          next.state is! FeastPlanningTimings) {
        return;
      }
      switch (next.state) {
        case FeastPlanningKitchen():
          unawaited(showKitchen());
        case FeastPlanningTimings(:final question?) when !next.frozen:
          unawaited(showQuestion(question));
        case FeastPlanningPast():
          // Past everywhere: the timeline is all there is.
          context.replaceOnce(feastPlanRoute(feastId));
        default:
          break;
      }
    });

    void stop() => unawaited(controller.stop());

    final name = feastPlanningName(state);
    final body = switch (state) {
      FeastPlanningOpening() ||
      FeastPlanningPast() => const _Waiting('Catching up with Ansi…'),
      FeastPlanningCatchingUp() => const _Waiting(
        'Catching up with your recipes…',
      ),
      FeastPlanningKitchen() => const _Waiting(null),
      FeastPlanningUnreachable(:final nextTryAt) => _Unreachable(
        nextTryAt: nextTryAt,
        onTryNow: () => unawaited(controller.tryNow()),
        onBack: leave,
      ),
      FeastPlanningNotPlanned() => _Ending(
        heading: 'Not planned yet.',
        body:
            'Claude works out the timings for every dish, and asks you about '
            'any clash.',
        actions: [
          FButton(
            key: const ValueKey('feast-plan-it'),
            onPress: screen.frozen ? null : () => unawaited(controller.plan()),
            child: const Text('Plan the feast'),
          ),
        ],
      ),
      FeastPlanningGone() => _Ending(
        heading: 'This feast isn’t on the Week any more.',
        body: 'It was taken off, here or on another phone.',
        actions: [
          FButton(onPress: leave, child: const Text('Back to the Week')),
        ],
      ),
      FeastPlanningRecipes() => _RecipesBody(
        state: state,
        onStop: stop,
        send: screen.send,
      ),
      FeastPlanningTimings() => _TimingsBody(
        state: state,
        onStop: stop,
        send: screen.send,
      ),
      FeastPlanningReady() => _ReadyBody(state: state, feastId: feastId),
      FeastPlanningNotQuite() => _NotQuiteBody(
        state: state,
        controller: controller,
      ),
      FeastPlanningStopped(:final by, :final spentUsd) => _Ending(
        heading: 'Planning stopped.',
        body:
            '${by == null ? '' : '$by '}Nothing more is spent.\n'
            'Spent so far: ${formatFeastSpend(spentUsd)} on your Claude key',
        actions: [
          FButton(
            key: const ValueKey('feast-start-over'),
            onPress: () => unawaited(controller.startOver()),
            child: const Text('Start over'),
          ),
          FButton(
            variant: FButtonVariant.ghost,
            onPress: () => context.goOnce('/week'),
            child: const Text('Back to the Week'),
          ),
        ],
      ),
      FeastPlanningFailed(:final message, :final error, :final canTryAgain) =>
        _Ending(
          heading: 'Couldn’t plan the feast.',
          body: message,
          actions: _retry(controller, error, canTryAgain: canTryAgain),
        ),
    };
    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(name ?? 'Feast', style: ansiHeaderTitle()),
        prefixes: [FHeaderAction.back(onPress: leave)],
      ),
      child: Column(
        children: [
          if (state is! FeastPlanningOpening &&
              state is! FeastPlanningUnreachable)
            FeastServerStrip(screen.strip),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              // Offline: the last state this device saw, greyed; nothing
              // sends until a read works again.
              child: screen.frozen
                  ? IgnorePointer(child: Opacity(opacity: 0.45, child: body))
                  : body,
            ),
          ),
        ],
      ),
    );
  }

  static List<Widget> _retry(
    FeastPlanningController controller,
    Object error, {
    required bool canTryAgain,
  }) => [
    if (canTryAgain)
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
}

/// The feast's name as the planning screen has it; null while not known.
String? feastPlanningName(FeastPlanningState s) => switch (s) {
  FeastPlanningKitchen(:final feast) => feast.name,
  FeastPlanningCatchingUp(:final name) => name,
  FeastPlanningNotPlanned(:final name) => name,
  FeastPlanningRecipes(:final facts) => facts.name,
  FeastPlanningTimings(:final facts) => facts.name,
  FeastPlanningReady(:final facts) => facts.name,
  FeastPlanningNotQuite(:final facts) => facts.name,
  FeastPlanningStopped(:final facts) => facts.name,
  FeastPlanningFailed(:final facts) => facts?.name,
  FeastPlanningOpening() ||
  FeastPlanningUnreachable() ||
  FeastPlanningGone() ||
  FeastPlanningPast() => null,
};

/// The strip under the header, in the words of a feast's planning.
class FeastServerStrip extends StatelessWidget {
  const FeastServerStrip(this.strip, {super.key});

  final FeastStrip strip;

  static String _clock(DateTime at) => formatClock(at.hour * 60 + at.minute);

  @override
  Widget build(BuildContext context) => switch (strip) {
    FeastStripNone() => const SizedBox.shrink(),
    FeastStripReconnecting(:final updatedAt) => AnsiServerStrip(
      tone: AnsiServerStripTone.grey,
      text: 'Reconnecting to Ansi · updated ${_clock(updatedAt)}',
    ),
    FeastStripOffline(:final asOf) => AnsiServerStrip(
      tone: AnsiServerStripTone.amber,
      text: 'Offline · as of ${_clock(asOf)} · trying again',
    ),
  };
}

/// A spinner, and what it waits on.
class _Waiting extends StatelessWidget {
  const _Waiting(this.text);

  final String? text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 60),
    child: Column(
      children: [
        const Center(child: FCircularProgress()),
        if (text case final text?) ...[
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: ansiMono(size: 11.5, color: AnsiColors.muted),
          ),
        ],
      ],
    ),
  );
}

/// The first read failed: nothing has been concluded, and it tries again.
class _Unreachable extends HookWidget {
  const _Unreachable({
    required this.nextTryAt,
    required this.onTryNow,
    required this.onBack,
  });

  final DateTime? nextTryAt;
  final VoidCallback onTryNow;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final now = useState(DateTime.now());
    useEffect(() {
      final timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => now.value = DateTime.now(),
      );
      return timer.cancel;
    }, const []);
    final left = nextTryAt?.difference(now.value);
    final seconds = left == null ? null : (left.inMilliseconds / 1000).ceil();
    return _Ending(
      heading: 'Can’t reach Ansi.',
      body:
          'Planning happens on Ansi’s server, so nothing has been started '
          'or lost here. This page carries on when the phone is back '
          'online.${seconds == null || seconds <= 0 ? '' : '\nTrying '
                    'again in $seconds s'}',
      actions: [
        FButton(
          key: const ValueKey('feast-try-now'),
          onPress: onTryNow,
          child: const Text('Try now'),
        ),
        FButton(
          variant: FButtonVariant.ghost,
          onPress: onBack,
          child: const Text('Back'),
        ),
      ],
    );
  }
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

/// Said on every wait screen: the server carries on whatever this phone does.
const feastSafeToLock =
    'Fine to lock the phone. Claude carries on, and every phone here shows '
    'it.';

/// The wait screens' foot: the sentence that says it is safe to go, and
/// *Stop planning*.
class _WaitFoot extends StatelessWidget {
  const _WaitFoot({required this.onStop, this.send});

  final VoidCallback onStop;

  /// A word on its way; *Stop planning* says so when it is the stop.
  final FeastSend? send;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 18),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(FLucideIcons.lock, size: 12, color: AnsiColors.muted),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              feastSafeToLock,
              style: ansiMono(size: 11, color: AnsiColors.muted),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: FButton(
          key: const ValueKey('feast-stop-planning'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          onPress: send?.sending ?? false ? null : onStop,
          child: Text(switch (send) {
            FeastSend(kind: FeastReplyKind.stop, sending: true) => 'Sending…',
            FeastSend(kind: FeastReplyKind.stop, sending: false) =>
              'Couldn’t send. Try again.',
            _ => 'Stop planning',
          }),
        ),
      ),
    ],
  );
}

class _RecipesBody extends StatelessWidget {
  const _RecipesBody({required this.state, required this.onStop, this.send});

  final FeastPlanningRecipes state;
  final VoidCallback onStop;
  final FeastSend? send;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Heading('Going through the recipes'),
      const SizedBox(height: 14),
      for (final r in state.rows)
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
      if (state.started case final started?) ...[
        const SizedBox(height: 10),
        _SaidRow('Started', started),
      ],
      _WaitFoot(onStop: onStop, send: send),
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
  const _TimingsBody({required this.state, required this.onStop, this.send});

  final FeastPlanningTimings state;
  final VoidCallback onStop;
  final FeastSend? send;

  @override
  Widget build(BuildContext context) {
    final facts = state.facts;
    final dishes = facts.dishes;
    final kitchen = facts.kitchen;
    final cooks = facts.cooks;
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
          state.answeredFirst ?? feastWaitLine(dishes, kitchen, cooks),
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
        if (facts.eatAt case final eatAt?)
          _SaidRow('Eat at', feastTimeLabel(eatAt)),
        if (cooks != null) _SaidRow('Cooks', '$cooks'),
        if (kitchen != null) _SaidRow('Kitchen', kitchen.describe()),
        if (state.started case final started?) _SaidRow('Started', started),
        for (final a in state.answers)
          _SaidRow(feastTopicLabel(a.topic), a.answer, note: a.who),
        _WaitFoot(onStop: onStop, send: send),
      ],
    );
  }
}

/// `Five dishes, one oven, two cooks. This takes 2 to 5 minutes.`, saying
/// only what this device knows.
String feastWaitLine(int dishes, HomeKitchen? kitchen, int? cooks) {
  final said = [
    feastCount(dishes, 'dish', 'dishes', capital: true),
    if (kitchen != null) feastCount(kitchen.ovens.length, 'oven', 'ovens'),
    if (cooks != null) feastCount(cooks, 'cook', 'cooks'),
  ];
  return '${said.join(', ')}. This takes 2 to 5 minutes.';
}

/// The plan's day in a few lines: when prepping starts, the first pan, the
/// oven, how many cooks share how many hands-on jobs, and when you eat.
List<(String, String)> feastYourDay(
  Map<String, Object?> planJson,
  FeastPlanningFacts facts,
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
    if (facts.cooks case final cooks?)
      (
        '$cooks ${cooks == 1 ? 'cook' : 'cooks'}',
        _jobs(tasks.where((t) => t.kind == FeastTaskKind.hands).length),
      ),
    if (facts.eatAt case final eatAt?) ('Eat', feastTimeLabel(eatAt)),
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
    final dishes = state.facts.dishes;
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
        for (final (label, value) in feastYourDay(state.plan, state.facts))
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
    final clashes = state.clashes;
    final still = clashes == null
        ? null
        : feastCount(
            clashes.length,
            'thing still clashes',
            'things still clash',
            capital: true,
          );
    final lead = state.capped
        ? 'Claude has spent ${formatFeastSpend(state.capUsd)} on this feast, '
              'which is as far as it goes on its own.'
        : 'Claude stopped before everything fit.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Not quite there', eyebrow: 'Feast'),
        const SizedBox(height: 10),
        Text(
          still == null ? lead : '$lead Here’s its best go. $still:',
          style: ansiSans(size: 14),
        ),
        const SizedBox(height: 8),
        for (final c in clashes ?? const <String>[])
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
        if (state.capped) ...[
          // At the cap (the board's *The $5 reached*).
          FButton(
            key: const ValueKey('feast-allow-more'),
            onPress: () => unawaited(controller.allowMore()),
            child: Text('Allow another ${_dollars(feastMoreUsd)}'),
          ),
          _Under(
            'Claude carries on from here, up to '
            '${_dollars(state.capUsd + feastMoreUsd)} for this feast.',
          ),
          if (state.hasBestGo) ...[
            FButton(
              key: const ValueKey('feast-use-as-is'),
              variant: FButtonVariant.outline,
              onPress: () => unawaited(controller.useAsItIs()),
              child: const Text('Use it as it is'),
            ),
            _Under(
              clashes!.length == 1
                  ? 'Keeps this plan, with the clash marked on the timeline.'
                  : 'Keeps this plan, with the clashes marked on the '
                        'timeline.',
            ),
          ],
          FButton(
            key: const ValueKey('feast-start-over'),
            variant: FButtonVariant.ghost,
            onPress: () => unawaited(controller.startOver()),
            child: const Text('Start over'),
          ),
        ] else ...[
          if (state.canKeepPlanning) ...[
            FButton(
              key: const ValueKey('feast-keep-planning'),
              onPress: () => unawaited(controller.keepPlanning()),
              child: const Text('Keep planning'),
            ),
            const _Under(
              'Claude carries on from here, with as much room again.',
            ),
          ],
          FButton(
            key: const ValueKey('feast-start-over'),
            variant: FButtonVariant.outline,
            onPress: () => unawaited(controller.startOver()),
            child: const Text('Start over'),
          ),
          const _Under(
            'Throws this away and starts from the beginning. Your recipes '
            'don’t need going through again.',
          ),
          if (state.hasBestGo)
            FButton(
              key: const ValueKey('feast-use-as-is'),
              variant: FButtonVariant.ghost,
              onPress: () => unawaited(controller.useAsItIs()),
              child: const Text('Use it as it is'),
            ),
        ],
      ],
    );
  }
}

/// `$5`, `$10`: a whole cap in whole dollars; anything else to the cent.
String _dollars(double usd) =>
    usd == usd.roundToDouble() ? '\$${usd.round()}' : formatFeastSpend(usd);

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
