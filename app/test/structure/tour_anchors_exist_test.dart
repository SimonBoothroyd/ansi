/// Structural: every place a tour points at is a place the app has, once.
///
/// A tour names its stops by id (`anchor: 'week.add'`) and a widget answers to
/// that id by wrapping itself in `TourAnchor(id: 'week.add', …)`
/// (`lib/shared/tour_anchor.dart`). Nothing at runtime ties the two: an id
/// that no widget carries is a stop whose card shows centred, with no hole,
/// on every phone, and nothing fails. A renamed or deleted anchor would do
/// exactly that to the welcome tour or a release note. Two widgets carrying
/// one id is the other half of the bug: the hole lands on whichever mounted
/// last.
///
/// **What it reads.** The ids carried: every `TourAnchor(id: '…'` in
/// `lib/` (comments blanked, strings kept), plus the four destinations in
/// `kNavAnchorIds`, which the bottom bar and the side nav both carry because
/// only one of them is ever drawn. The ids named: every `anchor: '…'` in
/// `lib/features/tour/domain/`, where the welcome tour and the release notes
/// live.
///
/// **What it can be defeated by**, stated plainly: an id built at runtime
/// (`TourAnchor(id: someVariable)`) is not seen, and neither is a stop named
/// outside the tour's domain folder. Both are deliberate: an anchor id is a
/// literal at the widget so this scan can read it.
///
/// Nor can it see one literal drawn many times, as a row widget in a list is:
/// that is the registry's half. In debug it reports two anchors mounted with
/// one id (`test/shared/tour_anchor_test.dart`), and a widget that repeats
/// takes a flag so only one instance carries the id (`AddMealLine.anchor`).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_scan.dart';

final _carried = RegExp(r"""TourAnchor\(\s*id:\s*'([^']+)'""");
final _named = RegExp(r"""anchor:\s*'([^']+)'""");
final _navList = RegExp(r'kNavAnchorIds\s*=\s*\[([^\]]*)\]');
final _quoted = RegExp("'([^']+)'");

void main() {
  test('structural: every tour stop names an anchor the app carries, once', () {
    final carried = <String, List<String>>{};
    for (final file in dartFiles(Directory('lib'))) {
      final source = blankComments(file.readAsStringSync());
      for (final m in _carried.allMatches(source)) {
        carried
            .putIfAbsent(m.group(1)!, () => [])
            .add('${file.path}:${lineOf(source, m.start)}');
      }
      for (final list in _navList.allMatches(source)) {
        for (final id in _quoted.allMatches(list.group(1)!)) {
          carried
              .putIfAbsent(id.group(1)!, () => [])
              .add('${file.path}:${lineOf(source, list.start)}');
        }
      }
    }

    final twice = [
      for (final MapEntry(key: id, value: sites) in carried.entries)
        if (sites.length > 1) '$id at ${sites.join(', ')}',
    ];
    expect(
      twice,
      isEmpty,
      reason:
          'one id, one anchor: the registry keeps whichever mounted last. '
          'Rename one:\n${twice.join('\n')}',
    );

    final missing = <String>[];
    final tour = Directory('lib/features/tour/domain');
    if (tour.existsSync()) {
      for (final file in dartFiles(tour)) {
        final source = blankComments(file.readAsStringSync());
        for (final m in _named.allMatches(source)) {
          if (!carried.containsKey(m.group(1))) {
            missing.add(
              '${file.path}:${lineOf(source, m.start)}: ${m.group(1)}',
            );
          }
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason:
          'a stop names an anchor no TourAnchor carries, so its card would '
          'show centred with no hole. Wrap the widget it means in '
          "TourAnchor(id: '…'):\n${missing.join('\n')}",
    );
  });
}
