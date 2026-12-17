/// The browser's side of a release over `package:web`; see
/// `browser_release_host.dart`.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../domain/release.dart';

class BrowserReleaseHost implements ReleaseHost {
  const BrowserReleaseHost();

  static const _reloadedForKey = 'ansi.reloaded_for';

  @override
  bool get available => true;

  /// `version.json`, beside `index.html`, read past the browser's cache and
  /// the host's: Pages serves it for ten minutes otherwise.
  @override
  Future<String?> liveRelease() async {
    try {
      final url = 'version.json?t=${DateTime.now().millisecondsSinceEpoch}';
      final response = await web.window
          .fetch(url.toJS, web.RequestInit(cache: 'no-store'))
          .toDart;
      if (!response.ok) return null;
      final body = (await response.text().toDart).toDart;
      return releaseFromVersionJson(body);
      // Offline, or a browser that refuses: the next check tries again.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  @override
  String? get reloadedFor => web.window.sessionStorage.getItem(_reloadedForKey);

  /// Navigates to the page with the release in its query, so neither the
  /// browser nor the host can answer from a cached `index.html`; that page
  /// names its scripts with the same query (`scripts/web_cache_bust.sh`). The
  /// hash router keeps the route.
  @override
  void reloadFor(String release) {
    web.window.sessionStorage.setItem(_reloadedForKey, release);
    final location = web.window.location;
    location.replace(
      '${location.pathname}?v=${Uri.encodeQueryComponent(release)}'
      '${location.hash}',
    );
  }
}
