/// Named places a tour can point at: a widget announces itself by id while it
/// is mounted, and nothing searches the tree for it.
///
/// The same id is carried on the phone and the wide layout (the four
/// destinations are [kNavAnchorIds] on the bottom bar and the side nav alike),
/// so a tour is not fenced to one form. Anchors go on chrome and on the first
/// rows a screen builds, never deep in a lazy list, where the row may not be
/// built. `test/structure/tour_anchors_exist_test.dart` fails on a tour that
/// names an id no anchor carries, and on two anchors with one id.
library;

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'tour_anchor.g.dart';

/// The four destinations' ids, index-aligned with the shell's branches. The
/// bottom bar and the side nav both carry them, never at once.
const kNavAnchorIds = ['nav.library', 'nav.week', 'nav.cook', 'nav.shop'];

/// The mounted anchors, by id.
class TourAnchorRegistry {
  final _anchors = <String, BuildContext>{};

  /// The context carrying [id], or null while none is mounted.
  BuildContext? operator [](String id) {
    final context = _anchors[id];
    return context != null && context.mounted ? context : null;
  }

  void register(String id, BuildContext context) => _anchors[id] = context;

  /// Forgets [id] only if [context] is the one holding it, so an anchor
  /// leaving after its replacement arrived does not take the new one too.
  void unregister(String id, BuildContext context) {
    if (identical(_anchors[id], context)) _anchors.remove(id);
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
