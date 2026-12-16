/// Receives a smoke run's screenshots (`integration_test/support/shots.dart`)
/// and writes each to a directory on this machine.
///
/// ```sh
/// dart tool/shot_sink.dart <dir> [port]     # port 8099 when not given
/// ```
///
/// `PUT /<name>.png` writes the body to `<dir>/<name>.png`, over any file of
/// that name; anything else is refused. It listens on the loopback address
/// only, which is the Mac itself for the iOS Simulator and, through `adb
/// reverse`, for an Android emulator. Run it through
/// `scripts/with_shot_sink.sh`, which starts it beside a command and stops it
/// after.
library;

import 'dart:io';
import 'dart:typed_data';

final _name = RegExp(r'^[\w.-]+\.png$');

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln('usage: dart tool/shot_sink.dart <dir> [port]');
    exit(2);
  }
  final dir = Directory(args[0])..createSync(recursive: true);
  final port = args.length > 1 ? int.parse(args[1]) : 8099;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('shot sink: writing to ${dir.path}, on port $port');
  await for (final request in server) {
    final segments = request.uri.pathSegments;
    final name = segments.length == 1 ? segments.single : '';
    if (request.method != 'PUT' || !_name.hasMatch(name)) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      continue;
    }
    final bytes = BytesBuilder(copy: false);
    await request.forEach(bytes.add);
    File('${dir.path}/$name').writeAsBytesSync(bytes.takeBytes());
    request.response.statusCode = HttpStatus.noContent;
    await request.response.close();
  }
}
