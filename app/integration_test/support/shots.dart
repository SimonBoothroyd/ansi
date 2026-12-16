/// Screenshots of a smoke run, for a person to look at: what the app drew,
/// frame by frame, named in the order the flow reached it.
///
/// Off unless the run is given somewhere to send them:
/// `make test-sim FILE=feast SHOTS=<dir>` starts the receiver
/// (`tool/shot_sink.dart`, by way of `scripts/with_shot_sink.sh`) and passes
/// its address as
/// `--dart-define=SMOKE_SHOTS=http://127.0.0.1:<port>`; each [shoot] then
/// sends one PNG there and the receiver writes it to `<dir>/<name>.png`.
/// The same address reaches the Mac from the iOS Simulator and, through
/// `adb reverse`, from CI's emulator.
///
/// The picture is Flutter's own frame, read off the root layer, so it is
/// identical on iOS and Android and needs no platform plugin: the status bar
/// and any system keyboard are not in it, and every sheet, dialog and toast
/// the app draws is. A shot that cannot be taken or sent says so in the log
/// and the run goes on — a picture never fails a smoke.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where shots go; empty when this run takes none.
const _sink = String.fromEnvironment('SMOKE_SHOTS');

/// Whether this run sends its shots anywhere.
bool get takingShots => _sink.isNotEmpty;

var _count = 0;

/// Sends the frame on screen now as `NN-name.png`, NN counting up from 01
/// through the file, so the directory lists in the order the flow ran.
///
/// Pumps a few frames first, so a tap's ripple and a sheet's last frame of
/// travel have landed; it never waits to settle, because a screen with a
/// spinner never does.
Future<void> shoot(WidgetTester tester, String name) async {
  if (!takingShots) return;
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  final file = '${(++_count).toString().padLeft(2, '0')}-$name.png';
  try {
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(view.paintBounds);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final client = HttpClient();
    try {
      final request = await client.putUrl(Uri.parse('$_sink/$file'));
      request.headers.contentType = ContentType('image', 'png');
      request.add(png!.buffer.asUint8List());
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode >= 300) {
        debugPrint('shot $file: the receiver said ${response.statusCode}');
      }
    } finally {
      client.close();
    }
  } on Object catch (e) {
    debugPrint('shot $file not taken: $e');
  }
}
