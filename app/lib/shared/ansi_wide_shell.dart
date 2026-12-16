/// The chrome around the whole app on a wide window: the sidebar or the icon
/// rail, drawn once beside every page.
///
/// It builds the router's outer `ShellRoute`, outside the navigator that holds
/// the tab shell and pushed pages, so a push keeps the chrome. The lit
/// destination is read from the location; nothing lit means a pushed page.
/// At [AnsiShell.bar] it returns the navigator untouched. On a full-screen
/// location ([ansiFullScreenLocation]) the chrome steps aside and the page's
/// own way back is the way out.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import 'ansi_layout.dart';
import 'ansi_side_nav.dart';

/// The pages that take the whole window on a wide screen: a feast's
/// timeline, propped on the counter.
final _fullScreen = [RegExp(r'^/feasts/[^/]+$')];

/// Whether [path] is a page the wide chrome steps aside for.
bool ansiFullScreenLocation(String path) =>
    _fullScreen.any((p) => p.hasMatch(path));

/// Keeps the pane's subtree (and the navigator inside it) when the sidebar
/// comes and goes beside it.
final _paneKey = GlobalKey(debugLabel: 'ansi wide pane');

class AnsiWideShell extends StatelessWidget {
  const AnsiWideShell({required this.child, this.sidebarExtra, super.key});

  /// The shell navigator: the tab shell and whatever is pushed over it.
  final Widget child;

  /// What the full sidebar holds above its footer door: the timers.
  final Widget? sidebarExtra;

  @override
  Widget build(BuildContext context) {
    final form = AnsiShell.of(context);
    if (!form.beside) return child;
    // The router rebuilds this builder on every location change.
    final path = GoRouter.of(context).state.uri.path;
    final lit = ansiBranchLocations.indexOf(path);
    return FScaffold(
      // The page inside owns its padding and keyboard inset; subtracting the
      // inset here too would subtract it twice.
      childPad: false,
      resizeToAvoidBottomInset: false,
      sidebar: ansiFullScreenLocation(path)
          ? null
          : AnsiSideNav(
              form: form,
              index: lit < 0 ? null : lit,
              extra: sidebarExtra,
            ),
      child: KeyedSubtree(key: _paneKey, child: child),
    );
  }
}
