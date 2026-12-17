/// A new release on the web: whether this build is out of date, and what it
/// does about it. Pure Dart; the browser's side is [ReleaseHost], in `data/`.
///
/// A tab left open across a release keeps running the old build, and the
/// server may refuse what the old build writes. So the tab asks which release
/// is live when it comes back to the front, every [kReleaseCheckEvery] while
/// it is in front, and at once when the server refuses a write. A different
/// release, whichever way it differs, is out of date. Coming back to the front
/// at a safe moment reloads at once, before the old build gets a tap; any
/// other time it shows the strip, whose *Reload* waits for a safe moment.
library;

import 'dart:convert';

/// How often a tab in front asks which release is live.
const kReleaseCheckEvery = Duration(minutes: 30);

/// Why a check runs: only [returned] may reload on its own.
enum ReleaseCheck { returned, timer, refusal }

/// What a check does.
enum ReleaseMove { none, reload, strip }

/// The tab routes a reload may happen on: Library, Week, Cook and Shop.
const kReleaseTabRoots = {'/', '/week', '/cook', '/shop'};

/// Whether [live] is a different release from the one running. A blank
/// running release (a local build) or no answer never is.
bool releaseDiffers({required String running, required String? live}) =>
    running.isNotEmpty && live != null && live.isNotEmpty && live != running;

/// What a check that found [live] does. [reloadedFor] is the release this
/// tab already reloaded for: if it is still out of date after that (the host
/// was still serving the old build), it shows the strip rather than reloading
/// again and again.
ReleaseMove releaseMove({
  required String running,
  required String? live,
  required ReleaseCheck why,
  required bool safe,
  required String? reloadedFor,
}) {
  if (!releaseDiffers(running: running, live: live)) return ReleaseMove.none;
  if (why == ReleaseCheck.returned && safe && reloadedFor != live) {
    return ReleaseMove.reload;
  }
  return ReleaseMove.strip;
}

/// Whether a reload now loses nothing: on a tab root with nothing over it,
/// no write on its way, no timer ringing and no field being typed in.
bool releaseMomentSafe({
  required String path,
  required bool overlaid,
  required int writing,
  required bool ringing,
  required bool typing,
}) =>
    kReleaseTabRoots.contains(path) &&
    !overlaid &&
    writing == 0 &&
    !ringing &&
    !typing;

/// The release a `version.json` names, or null when it names none.
String? releaseFromVersionJson(String body) {
  try {
    final json = jsonDecode(body);
    if (json is! Map) return null;
    final version = json['version'];
    return version is String && version.isNotEmpty ? version : null;
  } on FormatException {
    return null;
  }
}

/// The browser's side of a release: which one is live, the tab's memory of
/// a reload, and the reload.
abstract interface class ReleaseHost {
  /// False off the web, where nothing is checked.
  bool get available;

  /// The live release, read past every cache, or null when it can't be read.
  Future<String?> liveRelease();

  /// The release this tab last reloaded for, kept for the tab's session.
  String? get reloadedFor;

  /// Reloads onto [release]'s code, remembering it as [reloadedFor].
  void reloadFor(String release);
}
