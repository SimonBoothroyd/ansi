/// The tour engine: one overlay that dims the window, cuts a rounded hole
/// round a named anchor ([TourAnchor]) and hangs a card off it.
///
/// [AnsiTourOverlay] sits above both shells (the router's outer `ShellRoute`
/// builder), so the dim covers the sidebar as well as the page. A tour is a
/// list of [AnsiTourStep]s handed to [AnsiTour.start]. For each step the
/// overlay goes to the step's location, waits up to [kTourAnchorWait] for its
/// anchor, scrolls it into view and measures it, every frame, so the hole
/// follows a page that slides in or a row that resizes. An anchor that does
/// not arrive in time leaves the card centred with nothing cut out, and the
/// tour goes on; one that arrives later still gets its hole.
///
/// Between steps the hole glides; with reduced motion
/// ([MediaQuery.disableAnimationsOf]) it jumps. Every tap lands on the dim,
/// the hole included: the tour points at a control and never works it. The
/// system back gesture skips.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/theme/ansi_theme.dart';
import '../core/theme/ansi_tokens.dart';
import 'ansi_side_nav.dart' show ansiBranchLocations;
import 'guarded_navigation.dart';
import 'tour_anchor.dart';

part 'ansi_tour.g.dart';

/// How long a step waits for its anchor before its card is shown centred.
const kTourAnchorWait = Duration(milliseconds: 1500);

/// How long the hole takes to glide from one anchor to the next.
const kTourGlide = Duration(milliseconds: 320);

/// The widest a card is drawn: about a phone's width less its margins.
const double kTourCardMaxWidth = 400;

/// How often a step looks for its anchor while it waits.
const _poll = Duration(milliseconds: 50);

/// The dim: ink at 62 %.
const _scrim = Color(0x9E18211C);

/// How far the hole stands off its anchor, and its corner.
const double _holePad = 4;
const double _holeRadius = 12;

/// One card of a tour, and where it points.
class AnsiTourStep {
  const AnsiTourStep({
    required this.kicker,
    required this.title,
    required this.line,
    required this.skip,
    required this.next,
    this.anchor,
    this.route,
    this.progress,
  });

  /// The mono line over the title, set in capitals.
  final String kicker;
  final String title;
  final InlineSpan line;

  /// The quiet button, which ends the tour where it stands.
  final String skip;

  /// The primary button: the next step, or the end on the last.
  final String next;

  /// The [TourAnchor] id to cut the hole round; null centres the card.
  final String? anchor;

  /// The location to be on first. A tab root is gone to; anything else is
  /// pushed, so back returns from it once the tour is over.
  final String? route;

  /// Which dot is lit, of how many; null draws none.
  final ({int at, int of})? progress;
}

/// A tour in progress: its steps and the one on screen.
class AnsiTourRun {
  const AnsiTourRun(this.steps, this.index);

  final List<AnsiTourStep> steps;
  final int index;

  AnsiTourStep get step => steps[index];
}

/// The tour on screen, or null. One at a time: a second [start] replaces the
/// first without calling its end.
@Riverpod(keepAlive: true)
class AnsiTour extends _$AnsiTour {
  void Function({required bool finished})? _onEnd;

  @override
  AnsiTourRun? build() => null;

  /// Runs [steps] from the first. [onEnd] hears whether the last step's
  /// button ended it ([next]) or [skip] did.
  void start(
    List<AnsiTourStep> steps, {
    void Function({required bool finished})? onEnd,
  }) {
    if (steps.isEmpty) return;
    _onEnd = onEnd;
    state = AnsiTourRun(steps, 0);
  }

  /// The next step, or the end after the last.
  void next() {
    final run = state;
    if (run == null) return;
    if (run.index + 1 < run.steps.length) {
      state = AnsiTourRun(run.steps, run.index + 1);
    } else {
      _end(finished: true);
    }
  }

  void skip() => _end(finished: false);

  void _end({required bool finished}) {
    if (state == null) return;
    final onEnd = _onEnd;
    _onEnd = null;
    state = null;
    onEnd?.call(finished: finished);
  }
}

/// Draws the running tour over [child], the whole app's chrome and pages.
class AnsiTourOverlay extends ConsumerWidget {
  const AnsiTourOverlay({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(ansiTourProvider);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (run != null) _TourLayer(run: run),
      ],
    );
  }
}

class _TourLayer extends ConsumerStatefulWidget {
  const _TourLayer({required this.run});

  final AnsiTourRun run;

  @override
  ConsumerState<_TourLayer> createState() => _TourLayerState();
}

class _TourLayerState extends ConsumerState<_TourLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: kTourGlide,
    value: 1,
  );

  /// Bumped per arrival, so an arrival overtaken by the next step stops.
  int _arrival = 0;

  /// The step's anchor has been looked for and its card can show.
  bool _ready = false;

  /// The anchor the hole is cut round, once the step has arrived.
  String? _anchorId;

  /// The anchor's box in this layer's coordinates, re-measured every frame.
  Rect? _target;

  /// Where the hole was when the glide began.
  Rect? _from;

  @override
  void initState() {
    super.initState();
    _measureEachFrame();
    _afterFrame(_arrive);
  }

  @override
  void didUpdateWidget(_TourLayer old) {
    super.didUpdateWidget(old);
    if (identical(old.run.steps, widget.run.steps) &&
        old.run.index == widget.run.index) {
      return;
    }
    // The old card must not show the new step's words in the old place.
    _ready = false;
    _afterFrame(_arrive);
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  void _afterFrame(Future<void> Function() then) =>
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(then());
      });

  /// Goes to the step's location and looks for its anchor.
  Future<void> _arrive() async {
    final serial = ++_arrival;
    final step = widget.run.step;
    final route = step.route;
    if (route != null && context.topLocationPath != route) {
      if (ansiBranchLocations.contains(route)) {
        context.goOnce(route);
      } else {
        context.pushOnce(route);
      }
    }
    final anchors = ref.read(tourAnchorsProvider);
    final id = step.anchor;
    BuildContext? found;
    if (id != null) {
      var waited = Duration.zero;
      while (found == null && waited < kTourAnchorWait) {
        await Future<void>.delayed(_poll);
        if (!mounted || serial != _arrival) return;
        waited += _poll;
        found = anchors[id];
      }
    }
    if (!mounted || serial != _arrival) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (found != null && found.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          found,
          alignment: 0.3,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 250),
        ),
      );
    }
    setState(() {
      _from = _shownHole;
      _anchorId = id;
      _target = _measure(id);
      _ready = true;
    });
    if (reduced || _from == null) {
      _glide.value = 1;
    } else {
      unawaited(_glide.forward(from: 0));
    }
  }

  /// Re-measures the anchor after every frame that something else drew. It
  /// schedules no frame of its own, so a still screen stays still.
  void _measureEachFrame() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rect = _measure(_anchorId);
      if (rect != _target) setState(() => _target = rect);
      _measureEachFrame();
    });
  }

  /// The anchor [id]'s box in this layer's coordinates; null while it is not
  /// mounted, not laid out, or empty.
  Rect? _measure(String? id) {
    if (id == null) return null;
    final anchor = ref.read(tourAnchorsProvider)[id];
    final box = anchor?.findRenderObject();
    final layer = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty || layer is! RenderBox || !layer.hasSize) return null;
    final origin = layer.localToGlobal(Offset.zero);
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    ).shift(-origin);
  }

  /// The hole as drawn this frame: on its way from [_from] to [_target].
  Rect? get _shownHole {
    final target = _target;
    final from = _from;
    if (target == null) return null;
    if (from == null || _glide.isCompleted) return target;
    return Rect.lerp(from, target, Curves.easeInOut.transform(_glide.value));
  }

  @override
  Widget build(BuildContext context) {
    final tour = ref.read(ansiTourProvider.notifier);
    final step = widget.run.step;
    return BackButtonListener(
      onBackButtonPressed: () async {
        tour.skip();
        return true;
      },
      // Whatever is under the dim is out of reach, to a screen reader too.
      child: BlockSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: AnimatedBuilder(
            animation: _glide,
            builder: (context, _) {
              final hole = _shownHole?.inflate(_holePad);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: TourScrimPainter(hole: hole)),
                  if (_ready)
                    CustomMultiChildLayout(
                      delegate: _CardLayout(
                        hole: hole,
                        insets: MediaQuery.paddingOf(context),
                      ),
                      children: [
                        if (hole != null)
                          LayoutId(id: _Slot.arrow, child: const _Arrow()),
                        LayoutId(
                          id: _Slot.card,
                          child: TourCardView(
                            step: step,
                            onSkip: tour.skip,
                            onNext: tour.next,
                          ),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The dim with the hole cut out: one even-odd path, so nothing under the
/// hole is painted over, and a white ring round it.
class TourScrimPainter extends CustomPainter {
  const TourScrimPainter({this.hole});

  /// Null dims everything.
  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = this.hole;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (hole == null) {
      canvas.drawPath(path, Paint()..color = _scrim);
      return;
    }
    final round = RRect.fromRectAndRadius(
      hole,
      const Radius.circular(_holeRadius),
    );
    canvas
      ..drawPath(path..addRRect(round), Paint()..color = _scrim)
      ..drawRRect(
        round,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AnsiColors.surface,
      );
  }

  @override
  bool shouldRepaint(TourScrimPainter old) => old.hole != hole;
}

enum _Slot { card, arrow }

/// Hangs the card under the hole, or over it when there is no room below,
/// with the arrow on the card's edge under the hole's centre. No hole: the
/// card is centred.
class _CardLayout extends MultiChildLayoutDelegate {
  _CardLayout({required this.hole, required this.insets});

  final Rect? hole;

  /// The safe area, which the card stays inside.
  final EdgeInsets insets;

  static const double _margin = 14;
  static const double _gap = 14;

  @override
  void performLayout(Size size) {
    final width = math
        .max(0, math.min(size.width - 2 * _margin, kTourCardMaxWidth))
        .toDouble();
    final card = layoutChild(
      _Slot.card,
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        maxHeight: math.max(0, size.height - insets.vertical - 2 * _margin),
      ),
    );
    final hole = this.hole;
    if (hole == null) {
      positionChild(
        _Slot.card,
        Offset((size.width - width) / 2, (size.height - card.height) / 2),
      );
      return;
    }
    final left = (hole.center.dx - width / 2)
        .clamp(_margin, math.max(_margin, size.width - _margin - width))
        .toDouble();
    final below =
        hole.bottom + _gap + card.height <=
        size.height - insets.bottom - _margin;
    final top = below
        ? hole.bottom + _gap
        : math.max(insets.top + _margin, hole.top - _gap - card.height);
    positionChild(_Slot.card, Offset(left, top));
    if (hasChild(_Slot.arrow)) {
      layoutChild(_Slot.arrow, BoxConstraints.tight(_Arrow.size));
      final half = _Arrow.size.width / 2;
      final x = (hole.center.dx - half)
          .clamp(left + 16, math.max(left + 16, left + width - 16 - 2 * half))
          .toDouble();
      positionChild(
        _Slot.arrow,
        Offset(x, below ? top - half : top + card.height - half),
      );
    }
  }

  @override
  bool shouldRelayout(_CardLayout old) =>
      old.hole != hole || old.insets != insets;
}

/// The point on the card's edge, a square turned on its corner.
class _Arrow extends StatelessWidget {
  const _Arrow();

  static const size = Size(12, 12);

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: math.pi / 4,
    child: const DecoratedBox(
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(2)),
      ),
    ),
  );
}

/// A tour's card: kicker, title, line, then skip, the dots and the next
/// button.
class TourCardView extends StatelessWidget {
  const TourCardView({
    required this.step,
    required this.onSkip,
    required this.onNext,
    super.key,
  });

  final AnsiTourStep step;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final progress = step.progress;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4018211C),
            offset: Offset(0, 12),
            blurRadius: 30,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    step.kicker.toUpperCase(),
                    style: ansiLabel(color: AnsiColors.herb),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    step.title,
                    style: ansiSerif(
                      size: AnsiType.heading,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text.rich(step.line, style: ansiSans(size: 14, height: 1.45)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onSkip,
                  child: Text(step.skip),
                ),
                Expanded(
                  child: progress == null
                      ? const SizedBox.shrink()
                      : TourDots(at: progress.at, of: progress.of),
                ),
                FButton(
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onNext,
                  child: Text(step.next),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One dot per stop, the [at]th lit.
class TourDots extends StatelessWidget {
  const TourDots({required this.at, required this.of, super.key});

  final int at;
  final int of;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$at of $of',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= of; i++)
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              color: i == at ? AnsiColors.herb : AnsiColors.line,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}
