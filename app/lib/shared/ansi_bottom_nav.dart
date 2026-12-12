/// The app's bottom nav bar (Library · Week · Cook · Shop). One instance,
/// owned by the tab shell; it reads and drives the [StatefulNavigationShell].
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/ansi_theme.dart';
import 'tour_anchor.dart';

/// The four destinations, in the shell's branch order.
const _items = [
  (FLucideIcons.library, 'Library'),
  (FLucideIcons.calendarDays, 'Week'),
  (FLucideIcons.cookingPot, 'Cook'),
  (FLucideIcons.shoppingBasket, 'Shop'),
];

class AnsiBottomNav extends StatelessWidget {
  const AnsiBottomNav({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return FBottomNavigationBar(
      index: shell.currentIndex,
      // Re-tapping the selected tab sends that branch back to its root.
      onChange: (i) =>
          shell.goBranch(i, initialLocation: i == shell.currentIndex),
      children: [
        for (final (i, (icon, label)) in _items.indexed)
          TourAnchor(
            id: kNavAnchorIds[i],
            child: _NavItem(icon: icon, label: label),
          ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return FBottomNavigationBarItem(
      icon: Icon(icon),
      label: Text(
        label.toUpperCase(),
        // No colour or weight: Forui resolves the selected variant into an
        // ancestor DefaultTextStyle, which a Text's own value would override.
        style: ansiMonoInherit(size: 10, letterSpacing: 0.5),
      ),
    );
  }
}
