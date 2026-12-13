/// Named places a tour can point at: a widget announces itself by id while it
/// is mounted, and nothing searches the tree for it.
///
/// The same id is carried on the phone and the wide layout (the four
/// destinations are [kNavAnchorIds] on the bottom bar and the side nav alike),
/// so a tour is not fenced to one form. Anchors go on chrome and on the first
/// rows a screen builds, never deep in a lazy list, where the row may not be
/// built. `test/structure/tour_anchors_exist_test.dart` fails on a tour that
/// names an id no anchor carries, and on two anchors with one id in source;
/// [TourAnchorRegistry] reports, in debug, two mounted at once.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'tour_anchor.g.dart';

/// The four destinations' ids, index-aligned with the shell's branches. The
/// bottom bar and the side nav both carry them, never at once.
const kNavAnchorIds = ['nav.library', 'nav.week', 'nav.cook', 'nav.shop'];

/// The mounted anchors, by id.
///
/// One id is one place. An anchor leaves the registry when its element is
/// deactivated, so a widget swapped for its replacement in one frame (the
/// bottom bar for the side nav) never counts twice. Two anchors still holding
/// one id once a frame is done is a bug: in debug it is reported as a
/// [FlutterError], which fails the widget test that drew it. In release the
/// newest wins.
class TourAnchorRegistry {
  final _anchors = <String, List<BuildContext>>{};

  /// Ids with a check already waiting on the frame, so a frame that mounts
  /// seven duplicates reports once.
  final _checking = <String>{};

  /// The context carrying [id], or null while none is mounted.
  BuildContext? operator [](String id) {
    final held = _anchors[id] ?? const <BuildContext>[];
    for (final context in held.reversed) {
      if (context.mounted) return context;
    }
    return null;
  }

  void register(String id, BuildContext context) {
    final held = _anchors.putIfAbsent(id, () => []);
    if (held.any((c) => identical(c, context))) return;
    held.add(context);
    if (kDebugMode && held.length > 1) _checkAfterFrame(id);
  }

  /// Forgets [context] as a carrier of [id].
  void unregister(String id, BuildContext context) {
    final held = _anchors[id];
    if (held == null) return;
    held.removeWhere((c) => identical(c, context));
    if (held.isEmpty) _anchors.remove(id);
  }

  /// Reports [id] if more than one anchor still carries it once the frame
  /// that registered the second has settled.
  void _checkAfterFrame(String id) {
    if (!_checking.add(id)) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _checking.remove(id);
      final live = [...?_anchors[id]?.where((c) => c.mounted)];
      if (live.length < 2) return;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: FlutterError.fromParts([
            ErrorSummary('${live.length} TourAnchors carry the id "$id".'),
            ErrorDescription(
              'A tour stop points at one place, and the hole would land on '
              'whichever mounted last. Let exactly one widget carry the id.',
            ),
            for (final c in live)
              DiagnosticsProperty<BuildContext>('carried by', c),
          ]),
          library: 'tour anchors',
        ),
      );
    });
  }
}

@Riverpod(keepAlive: true)
TourAnchorRegistry tourAnchors(Ref ref) => TourAnchorRegistry();

/// Marks [child] as the place called [id] while it is mounted.
class TourAnchor extends ConsumerStatefulWidget {
  const TourAnchor({required this.id, required this.child, super.key});

  final String id;
  final Widget child;

  @override
  ConsumerState<TourAnchor> createState() => _TourAnchorState();
}

class _TourAnchorState extends ConsumerState<TourAnchor> {
  /// Held from the first dependency change, so [dispose] needs no `ref`.
  TourAnchorRegistry? _registry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registry ??= ref.read(tourAnchorsProvider);
    _registry!.register(widget.id, context);
  }

  @override
  void activate() {
    super.activate();
    _registry?.register(widget.id, context);
  }

  @override
  void deactivate() {
    // Out of the tree, even if only on its way to another spot in it.
    _registry?.unregister(widget.id, context);
    super.deactivate();
  }

  @override
  void didUpdateWidget(TourAnchor old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _registry
      ?..unregister(old.id, context)
      ..register(widget.id, context);
  }

  @override
  void dispose() {
    _registry?.unregister(widget.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
