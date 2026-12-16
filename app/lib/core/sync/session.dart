/// The signed-in session: ties Supabase auth to PowerSync.
///
/// [SessionController] drives a state machine ([SessionState]). First sign-in
/// onboards, refreshes the token, connects, waits for first sync and caches
/// the household; a relaunch with a cached household connects offline and
/// reconciles in the background. Auth events are serialised, never dropped.
///
/// A phone shows one home at a time: the access token's `household_id` claim
/// says which, and it is what PowerSync syncs. When the person's home changes
/// (ADR-0020 §3), the phone follows: it notices (a token naming another home,
/// or its own roster row saying it lives elsewhere), stops syncing down,
/// uploads its queue by hand, then clears and re-syncs. A phone that cannot
/// upload keeps working in the old home and tries again. The sequence:
/// `docs/design-docs/households-and-homes.md` §4; its parts: `follow.dart`.
/// [SessionController.switchHousehold] is the same follow, after the server
/// records a choice made on this phone.
library;

import 'dart:async';
import 'dart:convert';

import 'package:powersync/powersync.dart'
    show PowerSyncBackendConnector, PowerSyncDatabase;
import 'package:powersync/sqlite3_common.dart' show ResultSet;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/books/data/book_repository_impl.dart';
import '../../features/push/data/push_providers.dart';
import '../config/env.dart';
import '../observability/crash_sink.dart';
import 'auth_events.dart';
import 'connector.dart';
import 'database.dart';
import 'device_prefs.dart';
import 'dropped_write.dart';
import 'follow.dart';
import 'sync_health.dart';

part 'session.g.dart';

/// The signed-in user and the household their writes belong to.
typedef AppSession = ({String userId, String householdId});

/// Where the session machine is; the router gates on it.
sealed class SessionState {
  const SessionState();
}

/// No Supabase session — the router shows the sign-in gate.
final class SessionSignedOut extends SessionState {
  const SessionSignedOut();
}

/// Signed in; onboarding and the PowerSync connect are in flight.
final class SessionConnecting extends SessionState {
  const SessionConnecting({this.moving = false});

  /// The phone is changing household (`switchHousehold`), not signing in.
  final bool moving;
}

/// Session establishment failed. The connecting screen shows [message] with
/// retry and sign-out.
final class SessionError extends SessionState {
  const SessionError(this.message, {this.accountMissing = false});

  /// [message] for the one failure retry cannot fix — see [accountMissing].
  static const accountMissingMessage =
      'This account no longer exists on the server — it was probably removed '
      'by a database reset. Sign out and sign in again.';

  final String message;

  /// The server has no such user (see [_isMissingAccount]), so retry cannot
  /// help and the connecting screen leads with sign-out. Never inferred from
  /// a network or generic server failure.
  final bool accountMissing;
}

/// Fully established: PowerSync connected and the household resolved.
final class SessionReady extends SessionState {
  const SessionReady(this.session, {String? cookbookId})
    : _cookbookId = cookbookId;

  final AppSession session;
  final String? _cookbookId;

  /// The household whose recipes, books and ingredients this one uses
  /// (`household.cookbook_id`, 0062): its own id unless it shares another's.
  String get cookbookId => _cookbookId ?? session.householdId;
}

@Riverpod(keepAlive: true)
SupabaseClient supabaseClient(Ref ref) => Supabase.instance.client;

/// Calls the idempotent `ensure_onboarded` RPC and returns the household id.
/// A provider so tests can fake the network boundary.
@Riverpod(keepAlive: true)
Future<String> Function() ensureOnboarded(Ref ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return () async =>
      (await supabase.rpc<dynamic>('ensure_onboarded')).toString();
}

/// Postgres `foreign_key_violation`, the `code` of a [PostgrestException].
const _foreignKeyViolation = '23503';

/// Whether [e] is `ensure_onboarded` refusing a user the server has dropped,
/// as a local `supabase db reset` leaves behind.
///
/// `auth.uid()` comes from the JWT unchecked, and the RPC's only foreign key
/// that can fail is `household_member.auth_user_id → auth.users`.
bool _isMissingAccount(Object e) =>
    e is PostgrestException && e.code == _foreignKeyViolation;

/// Local user-id → household-id cache, so an offline relaunch reaches the
/// Library without the onboarding RPC. Written only after a full first
/// sign-in; forgotten while the phone changes household; cleared on sign-out.
abstract interface class HouseholdCache {
  /// The household [userId] resolved to on this device, or null.
  Future<String?> read(String userId);

  /// Records [householdId] as [userId]'s household on this device.
  Future<void> write(String userId, String householdId);

  /// Forgets [userId]'s household, so the next launch takes the full path.
  Future<void> forget(String userId);

  /// Forgets the cached households and everything in
  /// [DevicePrefs.sweptOnSignOut].
  Future<void> clear();
}

/// [HouseholdCache] over [SharedPreferences].
class SharedPrefsHouseholdCache implements HouseholdCache {
  static const _prefix = DevicePrefs.householdIdPrefix;

  @override
  Future<String?> read(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_prefix$userId');
  }

  @override
  Future<void> write(String userId, String householdId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$userId', householdId);
  }

  @override
  Future<void> forget(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$userId');
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final stale = prefs.getKeys().where(
      (k) => DevicePrefs.sweptOnSignOut.any(k.startsWith),
    );
    for (final key in stale.toList()) {
      await prefs.remove(key);
    }
  }
}

@Riverpod(keepAlive: true)
HouseholdCache householdCache(Ref ref) => SharedPrefsHouseholdCache();

/// How long [SessionController.switchHousehold] waits for this phone's writes
/// to upload before refusing. A provider so tests can shorten it.
@Riverpod(keepAlive: true)
Duration switchUploadWait(Ref ref) => const Duration(seconds: 15);

/// Builds the connector PowerSync syncs through, which is also what a follow
/// uploads through by hand. A provider so tests can fake the server.
@Riverpod(keepAlive: true)
PowerSyncBackendConnector Function() syncConnector(Ref ref) =>
    () => AnsiConnector(
      ref.read(supabaseClientProvider),
      // The sync-health banner reads this list.
      onDropped: ref.read(droppedWritesProvider.notifier),
    );

/// How long a follow that could not finish (no network, or an upload that
/// would not go) waits before trying again. A provider so tests can drive it.
@Riverpod(keepAlive: true)
Duration followRetry(Ref ref) => const Duration(seconds: 30);

/// [SessionController.switchHousehold] refused because this phone still holds
/// writes the server has not seen. Moving would clear them.
class PendingUploadsException implements Exception {
  const PendingUploadsException();

  static const message =
      'Some changes on this phone haven’t reached the server yet. Try again '
      'once they have.';

  @override
  String toString() => message;
}

/// [SessionController.switchHousehold] was asked while the session is not
/// established, or while it is busy with other session work.
class SessionBusyException implements Exception {
  const SessionBusyException();

  static const message = 'This phone is busy syncing. Try again in a moment.';

  @override
  String toString() => message;
}

@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  StreamSubscription<AuthState>? _sub;
  bool _busy = false;
  bool _hasQueued = false;
  Session? _queued;

  /// A follow this phone owes: syncing down is stopped and the queue waits
  /// to upload ([_follow]). The phone keeps working in the home it shows.
  bool _held = false;

  /// The owed follow moves even if the token still names this home: the
  /// server recorded a choice ([switchHousehold], [_reconcile]).
  bool _heldForce = false;

  /// The next try at the owed follow.
  Timer? _retry;

  /// This person's own roster row in the home shown ([_watchRoster]).
  StreamSubscription<ResultSet>? _roster;
  String? _rosterHome;

  /// The roster row last acted on ([rosterSignature]), so one row asks the
  /// server once.
  String? _rosterSeen;

  @override
  SessionState build() {
    final supabase = ref.watch(supabaseClientProvider);
    _sub = authEvents(
      supabase.auth,
      ref.read(crashSinkProvider),
    ).listen((data) => _handle(data.session));
    listenSelf((_, next) => _watchRoster(next));
    ref.onDispose(() {
      _sub?.cancel();
      _roster?.cancel();
      _retry?.cancel();
    });
    // A restored session does not re-emit, so handle the current one after
    // build returns. Read at execution time so a stale snapshot cannot
    // clobber an auth event that lands first.
    scheduleMicrotask(() => _handle(supabase.auth.currentSession));
    return supabase.auth.currentSession == null
        ? const SessionSignedOut()
        : const SessionConnecting();
  }

  /// Serialises auth events, keeping the latest that arrives while busy.
  /// Dropping one could let a sign-out during onboarding skip
  /// [PowerSyncDatabase.disconnectAndClear].
  Future<void> _handle(Session? session) async {
    if (_busy) {
      _queued = session;
      _hasQueued = true;
      return;
    }
    await _exclusive(() => _process(session));
  }

  /// Runs [body] holding the session lock, then the auth event that arrived
  /// meanwhile, if any.
  Future<T> _exclusive<T>(Future<T> Function() body) async {
    _busy = true;
    try {
      return await body();
    } finally {
      _busy = false;
      if (_hasQueued) {
        final next = _queued;
        _queued = null;
        _hasQueued = false;
        await _handle(next);
      }
    }
  }

  Future<void> _process(Session? session) async {
    final db = ref.read(powerSyncDatabaseProvider);
    final cache = ref.read(householdCacheProvider);

    if (session == null) {
      _owe(held: false);
      if (state is SessionSignedOut) return;
      try {
        await db.disconnectAndClear();
        await cache.clear();
      } finally {
        // Even a failed teardown must not strand the UI behind the gate.
        state = const SessionSignedOut();
      }
      return;
    }

    final userId = session.user.id;
    if (state case SessionReady(
      session: final active,
    ) when active.userId == userId) {
      // A routine token refresh, unless it names another home: the person
      // moved, here or on another phone, and this one follows. PowerSync
      // would otherwise sync the new home under the old one's id.
      final claimed = householdIdFromAccessToken(session.accessToken);
      if (claimed == null) return;
      if (claimed == active.householdId) {
        // Moved back before this phone followed: nothing is owed.
        if (_held && !_heldForce) await _resume(db);
        return;
      }
      // An owed follow's own retry finishes it. Starting another here would
      // loop: each try refreshes the token, and that is this event.
      if (_held) return;
      await _follow(userId);
      return;
    }

    state = const SessionConnecting();
    try {
      final cached = await cache.read(userId);
      if (cached != null) {
        // Already onboarded on this device: show it without the network. A
        // token naming another home means the person moved while this phone
        // was away, so it follows rather than syncing that home in.
        final claimed = householdIdFromAccessToken(session.accessToken);
        final moved = claimed != null && claimed != cached;
        if (!moved) await _connect(db);
        state = SessionReady((
          userId: userId,
          householdId: cached,
        ), cookbookId: await _cookbookOf(db, cached));
        if (moved) {
          await _follow(userId);
        } else {
          unawaited(_reconcile(userId));
        }
        return;
      }
      await _establish(userId);
    } on Exception catch (e) {
      state = _failure(e);
    }
  }

  /// The full path: resolve the household, connect, wait for the first sync,
  /// seed the default book, cache.
  Future<void> _establish(String userId) async {
    final db = ref.read(powerSyncDatabaseProvider);
    final auth = ref.read(supabaseClientProvider).auth;
    final householdId = await ref.read(ensureOnboardedProvider)();
    // A fresh sign-up's token lacks the `household_id` claim the sync rules
    // bucket on, and connecting with it yields an empty first sync that
    // wipes local optimistic rows. Refresh first.
    await auth.refreshSession();
    await _connect(db);
    // Let an existing household's books arrive before seeding one, so a
    // second device does not create a duplicate default book.
    await db.waitForFirstSync();
    // A book belongs to the cookbook, which may be another household's.
    final cookbookId = await _cookbookOf(db, householdId);
    // Built directly: `bookRepositoryProvider` reads `currentCookbookId`,
    // which throws until this method sets the state. A failure here lands
    // as a SessionError.
    await SqliteBookRepository(db, householdId: cookbookId).ensureDefaultBook();
    // Cache last: the fast path skips first-sync and default-book, so it
    // must only run on a device that completed them.
    await ref.read(householdCacheProvider).write(userId, householdId);
    state = SessionReady((
      userId: userId,
      householdId: householdId,
    ), cookbookId: cookbookId);
  }

  /// The cookbook [householdId] uses, from its synced row. A row synced before
  /// 0062 has no value, and then the household is its own cookbook, which is
  /// what every household was.
  Future<String> _cookbookOf(PowerSyncDatabase db, String householdId) async {
    final rows = await db.getAll(
      'SELECT cookbook_id FROM household WHERE id = ?',
      [householdId],
    );
    final id = rows.isEmpty ? null : rows.first['cookbook_id'] as String?;
    return id == null || id.isEmpty ? householdId : id;
  }

  SessionError _failure(Exception e) => _isMissingAccount(e)
      ? const SessionError(
          SessionError.accountMissingMessage,
          accountMissing: true,
        )
      : SessionError('$e');

  /// Follows the person to the home their token names (ADR-0020 §3, the
  /// design doc's §4). Runs under the session lock, from a ready session.
  ///
  /// 1. The caller noticed: a token naming another home, the roster row, a
  ///    choice recorded on the server.
  /// 2. Syncing down stops, so the new home's rows never land beside this
  ///    one's.
  /// 3. The queue uploads by hand ([uploadQueue]). It lands where it was
  ///    made, because the server asks whether a row is in the caller's
  ///    household, not whether it matches the claim.
  /// 4. A fresh token confirms the phone is online and says where the person
  ///    lives now. Unless [force], a token naming this home (moved back) or
  ///    none resumes syncing here and nothing else happens.
  /// 5. Behind the connecting screen, the last writes go up, the local copy
  ///    is cleared and the new home syncs.
  ///
  /// Until step 5 starts, a failure (offline, an upload that will not go)
  /// keeps the phone working in the old home, with syncing down stopped, and
  /// tries again after [followRetryProvider], on "Try now" ([reconnect]), or
  /// at the next launch. Nothing queued is cleared before it is up. A failure
  /// once the copy is cleared lands as a [SessionError] whose retry finishes
  /// the move.
  Future<void> _follow(String userId, {bool force = false}) async {
    final current = state;
    if (current is! SessionReady || current.session.userId != userId) return;
    final home = current.session.householdId;
    final db = ref.read(powerSyncDatabaseProvider);
    final auth = ref.read(supabaseClientProvider).auth;
    final connector = ref.read(syncConnectorProvider)();

    await db.disconnect();
    _owe(held: true, force: force);
    try {
      if (!await uploadQueue(db, connector)) return _scheduleRetry();
      await auth.refreshSession();
      final named = householdIdFromAccessToken(
        auth.currentSession?.accessToken,
      );
      if (!_heldForce && (named == null || named == home)) {
        return await _resume(db);
      }
      // Writes made while the queue went up go too, now that nothing new
      // can be written.
      state = const SessionConnecting(moving: true);
      if (!await uploadQueue(db, connector)) {
        state = current;
        return _scheduleRetry();
      }
    } on Exception {
      if (state is! SessionReady) state = current;
      return _scheduleRetry();
    }

    _owe(held: false);
    try {
      // Forgotten first, so a failure below retries on the full path.
      await ref.read(householdCacheProvider).forget(userId);
      await db.disconnectAndClear();
      await _establish(userId);
    } on Exception catch (e) {
      state = _failure(e);
    }
  }

  /// Records whether a follow is owed; clearing it also cancels its retry
  /// and stops the stall clock.
  void _owe({required bool held, bool force = false}) {
    _held = held;
    _heldForce = held && (_heldForce || force);
    if (held) return;
    _retry?.cancel();
    ref.read(followUploadFailingProvider.notifier).clear();
  }

  /// Syncs the home shown again: the follow is no longer owed.
  Future<void> _resume(PowerSyncDatabase db) async {
    _owe(held: false);
    await _connect(db);
  }

  /// The follow could not finish: the sync-health clock starts (the banner's
  /// "Try now" is [reconnect]), and it tries again later.
  void _scheduleRetry() {
    ref.read(followUploadFailingProvider.notifier).failed(DateTime.now());
    _retry?.cancel();
    _retry = Timer(ref.read(followRetryProvider), _retryFollow);
  }

  void _retryFollow() {
    if (!ref.mounted || !_held) return;
    final current = state;
    if (current is! SessionReady) return;
    if (_busy) return _scheduleRetry();
    unawaited(_exclusive(() => _follow(current.session.userId)));
  }

  /// Watches this person's own roster row in the home shown, for the move
  /// it reports before the token does ([livesElsewhere]). Re-pointed each
  /// time the home shown changes; stopped without a session.
  void _watchRoster(SessionState next) {
    final home = next is SessionReady ? next.session.householdId : null;
    if (home == _rosterHome) return;
    unawaited(_roster?.cancel());
    _roster = null;
    _rosterHome = home;
    _rosterSeen = null;
    if (next is! SessionReady || home == null) return;
    final member = memberIdFromAccessToken(
      ref.read(supabaseClientProvider).auth.currentSession?.accessToken,
    );
    if (member == null) return;
    final userId = next.session.userId;
    _roster = ref
        .read(powerSyncDatabaseProvider)
        .watch(ownRosterRowSql, parameters: [member])
        .listen(
          (rows) {
            if (rows.isEmpty || !livesElsewhere(rows.first, home)) return;
            final seen = rosterSignature(rows.first);
            if (seen != _rosterSeen) unawaited(_askWhereTheyLive(userId, seen));
          },
          // A watch on a closing database; the next session watches anew.
          onError: (Object _) {},
        );
  }

  /// The roster says the person lives elsewhere: a fresh token says whether
  /// this phone should follow. While a sign-in's token names its own choice
  /// (0062), it still names this home, and nothing happens.
  Future<void> _askWhereTheyLive(String userId, String seen) async {
    // Work under way, or an owed follow, gets there on its own.
    if (_busy || _held) return;
    await _exclusive(() async {
      final current = state;
      if (current is! SessionReady || current.session.userId != userId) {
        return;
      }
      final auth = ref.read(supabaseClientProvider).auth;
      try {
        await auth.refreshSession();
      } on Exception {
        // Offline: the token's next refresh carries the same news.
        return;
      }
      _rosterSeen = seen;
      final named = householdIdFromAccessToken(
        auth.currentSession?.accessToken,
      );
      if (named == null || named == current.session.householdId) return;
      await _follow(userId);
    });
  }

  /// Waits for this phone's queued writes to upload, up to
  /// [switchUploadWaitProvider]; throws [PendingUploadsException] if some
  /// remain. Leaving a household would see them refused.
  Future<void> _awaitUploads(PowerSyncDatabase db) async {
    final deadline = DateTime.now().add(ref.read(switchUploadWaitProvider));
    while (await db.getNextCrudTransaction() != null) {
      if (!DateTime.now().isBefore(deadline)) {
        throw const PendingUploadsException();
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  /// Moves this phone into another household or home.
  ///
  /// [choose] is the server call that records the choice (switch, create or
  /// join) and returns the home. It runs only once this phone's writes have
  /// uploaded, because leaving a household would see them refused, and the
  /// phone follows only once it has succeeded, so a refused choice changes
  /// nothing here: its error is rethrown. The follow itself never throws; a
  /// failure before the local copy is cleared keeps this home and tries
  /// again, and one after lands as a [SessionError] whose retry finishes it.
  ///
  /// Online-only. Throws [SessionBusyException] unless a session is
  /// established and no other session work is running.
  Future<void> switchHousehold(Future<String> Function() choose) async {
    final current = state;
    if (current is! SessionReady || _busy) {
      throw const SessionBusyException();
    }
    final userId = current.session.userId;
    await _exclusive(() async {
      await _awaitUploads(ref.read(powerSyncDatabaseProvider));
      final householdId = await choose();
      if (householdId == current.session.householdId) return;
      await _follow(userId, force: true);
    });
  }

  Future<void> _connect(PowerSyncDatabase db) =>
      db.connect(connector: ref.read(syncConnectorProvider)());

  /// Re-runs `ensure_onboarded` behind a cached session, to heal drift.
  ///
  /// The server answers with the home this phone's token acts in. If it is
  /// not the cached one (the phone left it elsewhere, or the token followed
  /// a choice made on another phone), the local copy belongs to the wrong
  /// home, so the phone follows rather than relabelling it.
  Future<void> _reconcile(String userId) async {
    final String householdId;
    try {
      householdId = await ref.read(ensureOnboardedProvider)();
    } on Exception {
      // Offline or transient: the cached household stands.
      return;
    }
    if (state case SessionReady(
      session: final active,
    ) when active.userId == userId) {
      if (active.householdId == householdId) return;
      // Busy means an auth event is being handled; the next launch heals.
      if (_busy || _held) return;
      await _exclusive(() => _follow(userId, force: true));
    }
  }

  /// Restarts the sync connection, for the sync banner's "Try now".
  ///
  /// PowerSync stops uploading while disconnected until its own backoff
  /// reconnects. With a follow owed, it tries that instead, since connecting
  /// would sync the new home beside this one. A no-op unless a session is
  /// established.
  Future<void> reconnect() async {
    final current = state;
    if (current is! SessionReady) return;
    if (_held) {
      if (!_busy) await _exclusive(() => _follow(current.session.userId));
      return;
    }
    final db = ref.read(powerSyncDatabaseProvider);
    await db.disconnect();
    await _connect(db);
  }

  /// Re-attempts session establishment after a [SessionError].
  Future<void> retry() =>
      _handle(ref.read(supabaseClientProvider).auth.currentSession);

  /// Signs the user out; the auth-change listener tears down sync and clears
  /// local data.
  Future<void> signOut() async {
    // This device stops ringing for this person first, while the session can
    // still say so (`features/push`); best-effort, and bounded.
    await forgetPushDevice(ref);
    try {
      await ref.read(supabaseClientProvider).auth.signOut();
    } on Exception {
      // The server-side revoke can fail offline; the local session is removed
      // and the signed-out event fires regardless.
    }
  }
}

/// The household every repository write is scoped to. Read only behind the auth
/// gate — throws before a session is ready.
@Riverpod(keepAlive: true)
String currentHouseholdId(Ref ref) {
  final session = ref.watch(sessionControllerProvider);
  if (session is! SessionReady) {
    throw StateError(
      'currentHouseholdId read before a session was established',
    );
  }
  return session.session.householdId;
}

/// The cookbook every recipe, book and ingredient write is filed under: the
/// household's own id unless it shares another's (0062). Read only behind
/// the auth gate, like [currentHouseholdId].
@Riverpod(keepAlive: true)
String currentCookbookId(Ref ref) {
  final session = ref.watch(sessionControllerProvider);
  if (session is! SessionReady) {
    throw StateError('currentCookbookId read before a session was established');
  }
  return session.cookbookId;
}

/// The `member_id` claim of a Supabase access token: the household member the
/// signed-in person is (0055). Null for a token issued before the claim
/// existed, or one that cannot be read.
String? memberIdFromAccessToken(String? token) => _claimOf(token, 'member_id');

/// The `household_id` claim of a Supabase access token: the household the
/// phone syncs (0007, per sign-in since 0062). Null before onboarding, or for
/// a token that cannot be read.
String? householdIdFromAccessToken(String? token) =>
    _claimOf(token, 'household_id');

String? _claimOf(String? token, String key) {
  final parts = token?.split('.');
  if (parts == null || parts.length != 3) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final value = payload is Map ? payload[key] : null;
    return value is String && value.isNotEmpty ? value : null;
  } on FormatException {
    return null;
  }
}

/// The member signed in on this phone, live: re-read on every token issue, so
/// a session from before the claim existed picks it up at its next refresh.
/// Null with no session, no claim yet, or no cloud.
@Riverpod(keepAlive: true)
Stream<String?> currentMemberIdStream(Ref ref) async* {
  if (!Env.isConfigured) {
    yield null;
    return;
  }
  yield* watchCurrentMemberId(
    ref.watch(supabaseClientProvider).auth,
    ref.read(crashSinkProvider),
  );
}

/// [currentMemberIdStreamProvider]'s body, with the auth client passed in for
/// tests. An auth error ([authEvents]) emits nothing, so the last member id
/// stands through a refresh that could not reach the server.
Stream<String?> watchCurrentMemberId(
  GoTrueClient auth,
  CrashSink crashes,
) async* {
  yield memberIdFromAccessToken(auth.currentSession?.accessToken);
  yield* authEvents(
    auth,
    crashes,
  ).map((e) => memberIdFromAccessToken(e.session?.accessToken));
}

/// [currentMemberIdStream] as a plain value: who "I" am on this phone, or null
/// while that is not known — then nothing offers to tick for anyone.
@Riverpod(keepAlive: true)
String? currentMemberId(Ref ref) =>
    ref.watch(currentMemberIdStreamProvider).asData?.value;
