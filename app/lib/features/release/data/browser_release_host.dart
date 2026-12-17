/// The browser's side of a release, which only exists on the web. This is
/// the stub every other platform compiles; `browser_release_host_web.dart` is
/// the real one, chosen by the conditional import in `release_watch.dart`.
library;

import '../domain/release.dart';

/// Never checks: off the web an app store carries the release.
class BrowserReleaseHost implements ReleaseHost {
  const BrowserReleaseHost();

  @override
  bool get available => false;

  @override
  Future<String?> liveRelease() async => null;

  @override
  String? get reloadedFor => null;

  @override
  void reloadFor(String release) {}
}
