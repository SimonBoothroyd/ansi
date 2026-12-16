/// Unit tests for [SessionController]'s state machine, with every network /
/// database boundary faked (the mocking style follows connector_test.dart):
///
/// - fresh onboarding re-issues the access token BEFORE PowerSync connects
///   (the sign-up token lacks the `household_id` claim, so connecting with it
///   yields an empty first sync that wipes local rows);
/// - a cached household connects offline without awaiting the network RPC;
/// - failures surface as [SessionError] and retry() recovers, with a
///   server-side-deleted account ([SessionError.accountMissing]) told apart
///   from every other server error;
/// - auth events arriving mid-handle are queued (latest wins), so a sign-out
///   during onboarding still clears local data;
/// - an offline refresh error on the auth stream is noted, never reported:
///   no uncaught error, the session and the member id stand, and an expired
///   session still signs out;
/// - switching household waits for this phone's uploads, lets the server
///   choose first, and only then follows;
/// - following a move (ADR-0020 §3): the roster row saying the person lives
///   elsewhere asks for a fresh token; a token naming another home stops
///   syncing down, uploads the queue by hand, then clears and re-syncs; an
///   offline phone keeps its home with nothing cleared and follows once its
///   queue is up; a refused upload is dropped and reported and the follow
///   goes on; a token still naming this home changes nothing.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:ansi/core/observability/crash_sink.dart';
import 'package:ansi/core/sync/connector.dart';
import 'package:ansi/core/sync/database.dart';
import 'package:ansi/core/sync/dropped_write.dart';
import 'package:ansi/core/sync/follow.dart';
import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:powersync/powersync.dart';
import 'package:sqlite3/common.dart' show ResultSet, Row;
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabase extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

/// Records the PowerSync calls the controller makes; implements just enough of
/// the query surface for the book repository's `ensureDefaultBook`
/// (getOptional finds an existing book, execute adopts orphan recipes).
class _FakeDb extends Fake implements PowerSyncDatabase {
  _FakeDb(this.log);

  final List<String> log;

  /// Whether a write is still queued for upload: one book, put.
  bool pending = false;

  @override
  Future<CrudTransaction?> getNextCrudTransaction() async => pending
      ? CrudTransaction(
          transactionId: 1,
          crud: [
            CrudEntry(1, UpdateType.put, 'book', 'b9', 1, {
              'household_id': 'hh-1',
              'name': 'Queued',
            }),
          ],
          complete: ({String? writeCheckpoint}) async => pending = false,
        )
      : null;

  @override
  Future<void> disconnect() async {
    log.add('disconnect');
  }

  /// What the roster watch ([ownRosterRowSql]) sees; a test adds rows.
  final roster = StreamController<ResultSet>.broadcast(sync: true);

  /// The member id each roster watch was opened for.
  final watchedMembers = <Object?>[];

  @override
  Stream<ResultSet> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = const Duration(milliseconds: 30),
    Iterable<String>? triggerOnTables,
  }) {
    expect(sql, ownRosterRowSql);
    watchedMembers.add(parameters.single);
    return roster.stream;
  }

  /// Puts this person's own roster row on the watch.
  void rosterRow({Object? here, String? livesIn, String updatedAt = 't1'}) =>
      roster.add(
        ResultSet(
          ['here', 'lives_in', 'updated_at'],
          null,
          [
            [here, livesIn, updatedAt],
          ],
        ),
      );

  @override
  Future<void> connect({
    required PowerSyncBackendConnector connector,
    SyncOptions? options,
    Duration? crudThrottleTime,
    Map<String, dynamic>? params,
  }) async {
    log.add('connect');
  }

  @override
  Future<void> waitForFirstSync({StreamPriority? priority}) async {
    log.add('waitForFirstSync');
  }

  @override
  Future<void> disconnectAndClear({bool clearLocal = true}) async {
    log.add('disconnectAndClear');
  }

  @override
  Future<Row?> getOptional(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    log.add('ensureDefaultBook');
    return ResultSet(
      ['id', 'name'],
      null,
      [
        ['b1', 'Our Cookbook'],
      ],
    ).first;
  }

  @override
  Future<ResultSet> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    return ResultSet([], [], []);
  }

  /// The household's cookbook (0062), when a test gives one; none reads as
  /// the household's own.
  String? cookbook;

  @override
  Future<ResultSet> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => ResultSet(
    ['cookbook_id'],
    null,
    [
      if (cookbook != null) [cookbook],
    ],
  );
}

/// The server end of the hand upload: logs each try, and fails the way no
/// network does while [offline].
class _FakeConnector extends PowerSyncBackendConnector {
  _FakeConnector(this.log);

  final List<String> log;
  bool offline = false;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async => null;

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    log.add('upload');
    if (offline) throw const SocketException('Failed host lookup');
    await (await database.getNextCrudTransaction())?.complete();
  }
}

/// Refuses every write, as RLS does a row outside the caller's household.
class _RefusingTarget implements UploadTarget {
  static const refusal = PostgrestException(
    message: 'new row violates row-level security policy',
    code: '42501',
  );

  @override
  Future<void> upsert(
    String table,
    Map<String, dynamic> row, {
    required bool ignoreDuplicates,
  }) async => throw refusal;

  @override
  Future<void> insert(String table, Map<String, dynamic> row) async =>
      throw refusal;

  @override
  Future<void> update(String table, String id, Map<String, dynamic> v) async =>
      throw refusal;

  @override
  Future<String?> idWhere(String table, Map<String, Object> key) async => null;
}

class _RecordingDrops implements DroppedWriteSink {
  final writes = <DroppedWrite>[];

  @override
  void dropped(DroppedWrite write) => writes.add(write);
}

class _MemoryCache implements HouseholdCache {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String userId) async => values[userId];

  @override
  Future<void> write(String userId, String householdId) async {
    values[userId] = householdId;
  }

  @override
  Future<void> forget(String userId) async => values.remove(userId);

  @override
  Future<void> clear() async => values.clear();
}

Session _session(String userId) => Session(
  accessToken: 'token-$userId',
  tokenType: 'bearer',
  user: User(
    id: userId,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  ),
);

/// A session whose access token carries the `member_id` claim, and the
/// `household_id` one when [householdId] is given.
Session _memberSession(String userId, String memberId, {String? householdId}) {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final claims = {
    'sub': userId,
    'member_id': memberId,
    'household_id': ?householdId,
  };
  final token = '${part({'alg': 'none'})}.${part(claims)}.sig';
  return Session(
    accessToken: token,
    tokenType: 'bearer',
    user: _session(userId).user,
  );
}

/// Keeps what the controller hands the crash sink, split by channel.
class _RecordingCrashSink implements CrashSink {
  final reported = <Object>[];
  final noted = <Object>[];

  @override
  void report(Object error, StackTrace stack) => reported.add(error);

  @override
  void note(Object error, StackTrace stack) => noted.add(error);
}

/// Drains the microtask/event queue so the controller's async pipeline runs to
/// completion.
Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _MockSupabase supabase;
  late _MockAuth auth;
  late StreamController<AuthState> authEvents;
  late _FakeDb db;
  late _MemoryCache cache;
  late List<String> log;
  late Future<String> Function() onboard;
  late _RecordingCrashSink crashes;
  late PowerSyncBackendConnector connector;
  late Duration retryAfter;

  setUp(() {
    crashes = _RecordingCrashSink();
    supabase = _MockSupabase();
    auth = _MockAuth();
    authEvents = StreamController<AuthState>.broadcast(sync: true);
    log = [];
    db = _FakeDb(log);
    connector = _FakeConnector(log);
    retryAfter = const Duration(hours: 1);
    cache = _MemoryCache();
    onboard = () async {
      log.add('rpc');
      return 'hh-1';
    };

    when(() => supabase.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => authEvents.stream);
    when(() => auth.currentSession).thenReturn(null);
    when(() => auth.refreshSession()).thenAnswer((_) async {
      log.add('refresh');
      return AuthResponse();
    });
  });

  tearDown(() async {
    await authEvents.close();
    await db.roster.close();
  });

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        supabaseClientProvider.overrideWithValue(supabase),
        powerSyncDatabaseProvider.overrideWithValue(db),
        householdCacheProvider.overrideWithValue(cache),
        ensureOnboardedProvider.overrideWithValue(() => onboard()),
        switchUploadWaitProvider.overrideWithValue(Duration.zero),
        syncConnectorProvider.overrideWithValue(() => connector),
        followRetryProvider.overrideWith((ref) => retryAfter),
        crashSinkProvider.overrideWithValue(crashes),
        // Env is unconfigured under test, so the provider's own body yields
        // null; drive the real stream over the fake auth instead.
        currentMemberIdStreamProvider.overrideWith(
          (ref) => watchCurrentMemberId(auth, crashes),
        ),
      ],
    );
    addTearDown(c.dispose);
    // Activate the controller so it subscribes to auth changes (the app does
    // this once in AnsiApp).
    c.read(sessionControllerProvider);
    return c;
  }

  void signIn(String userId) {
    final session = _session(userId);
    when(() => auth.currentSession).thenReturn(session);
    authEvents.add(AuthState(AuthChangeEvent.signedIn, session));
  }

  void signOutEvent() {
    when(() => auth.currentSession).thenReturn(null);
    authEvents.add(const AuthState(AuthChangeEvent.signedOut, null));
  }

  group('fresh onboarding (no cached household)', () {
    test('onboards, re-issues the token BEFORE connect, caches', () async {
      final c = container();
      expect(c.read(sessionControllerProvider), isA<SessionSignedOut>());

      signIn('u1');
      await _settle();

      expect(
        log,
        ['rpc', 'refresh', 'connect', 'waitForFirstSync', 'ensureDefaultBook'],
        reason:
            'the token must be re-issued (with the household_id claim) '
            'before PowerSync connects, or the first sync comes back empty',
      );
      expect(
        c.read(sessionControllerProvider),
        isA<SessionReady>().having((s) => s.session, 'session', (
          userId: 'u1',
          householdId: 'hh-1',
        )),
      );
      expect(cache.values, {'u1': 'hh-1'});
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });

    test('a failure surfaces as SessionError and retry() recovers', () async {
      onboard = () async => throw Exception('network down');
      final c = container();

      signIn('u1');
      await _settle();

      expect(
        c.read(sessionControllerProvider),
        isA<SessionError>().having(
          (s) => s.message,
          'message',
          contains('network down'),
        ),
      );
      expect(log, isNot(contains('connect')));
      expect(cache.values, isEmpty, reason: 'a failed onboard must not cache');

      onboard = () async => 'hh-1';
      await c.read(sessionControllerProvider.notifier).retry();
      await _settle();

      expect(c.read(sessionControllerProvider), isA<SessionReady>());
      expect(cache.values, {'u1': 'hh-1'});
    });

    test(
      'a deleted account is called out, not left as a generic error',
      () async {
        // What a ghost user (JWT outliving a `supabase db reset`) gets back:
        // `ensure_onboarded`'s household_member insert trips the auth.users FK,
        // and PostgREST passes the SQLSTATE through as `code`.
        onboard = () async => throw const PostgrestException(
          message:
              'insert or update on table "household_member" violates foreign '
              'key constraint "household_member_auth_user_id_fkey"',
          code: '23503',
          details: 'Key (auth_user_id)=(u1) is not present in table "users".',
        );
        final c = container();

        signIn('u1');
        await _settle();

        expect(
          c.read(sessionControllerProvider),
          isA<SessionError>()
              .having((s) => s.accountMissing, 'accountMissing', isTrue)
              .having(
                (s) => s.message,
                'message',
                SessionError.accountMissingMessage,
              ),
        );
        expect(cache.values, isEmpty);
      },
    );

    test('other server errors stay generic', () async {
      // Not the FK: a 5xx-ish RPC failure is a real server problem, and
      // telling the user to sign out would mask it.
      onboard = () async => throw const PostgrestException(
        message: 'canceling statement due to statement timeout',
        code: '57014',
      );
      final c = container();

      signIn('u1');
      await _settle();

      expect(
        c.read(sessionControllerProvider),
        isA<SessionError>()
            .having((s) => s.accountMissing, 'accountMissing', isFalse)
            .having((s) => s.message, 'message', contains('statement timeout')),
      );
    });
  });

  group('cached household (relaunch)', () {
    test('connects offline without awaiting the network RPC', () async {
      cache.values['u1'] = 'hh-9';
      onboard = () async => throw Exception('offline');
      when(() => auth.currentSession).thenReturn(_session('u1'));

      final c = container();
      expect(c.read(sessionControllerProvider), isA<SessionConnecting>());
      await _settle();

      expect(
        c.read(sessionControllerProvider),
        isA<SessionReady>().having((s) => s.session, 'session', (
          userId: 'u1',
          householdId: 'hh-9',
        )),
      );
      expect(log, contains('connect'));
      // The fast path must not gate on first sync (nothing to wait for
      // offline) nor re-seed the default book.
      expect(log, isNot(contains('waitForFirstSync')));
      expect(log, isNot(contains('ensureDefaultBook')));
    });

    test('background reconcile moves a phone whose household drifted, '
        "clearing the other household's copy", () async {
      cache.values['u1'] = 'hh-stale';
      onboard = () async {
        log.add('rpc');
        return 'hh-1';
      };
      when(() => auth.currentSession).thenReturn(_session('u1'));

      final c = container();
      await _settle();

      expect(
        c.read(sessionControllerProvider),
        isA<SessionReady>().having(
          (s) => s.session.householdId,
          'householdId',
          'hh-1',
        ),
      );
      expect(log, containsAllInOrder(['rpc', 'disconnectAndClear', 'connect']));
      expect(cache.values, {'u1': 'hh-1'});
    });
  });

  group('sign-out', () {
    test('tears down sync and clears the cached household', () async {
      final c = container();
      signIn('u1');
      await _settle();
      expect(c.read(sessionControllerProvider), isA<SessionReady>());

      signOutEvent();
      await _settle();

      expect(c.read(sessionControllerProvider), isA<SessionSignedOut>());
      expect(log, contains('disconnectAndClear'));
      expect(cache.values, isEmpty);
    });

    test('a sign-out landing mid-onboarding is queued, not dropped', () async {
      final gate = Completer<String>();
      onboard = () {
        log.add('rpc');
        return gate.future;
      };
      final c = container();

      signIn('u1');
      await _settle();
      expect(log, ['rpc'], reason: 'onboarding is parked on the RPC');

      // The user signs out while the handler is still busy: the event must be
      // queued and processed afterwards, or local data leaks to the device's
      // next user.
      signOutEvent();
      await _settle();
      expect(log, isNot(contains('disconnectAndClear')));

      gate.complete('hh-1');
      await _settle();

      expect(c.read(sessionControllerProvider), isA<SessionSignedOut>());
      expect(log, contains('disconnectAndClear'));
      expect(cache.values, isEmpty);
    });
  });

  group('switching household', () {
    Future<ProviderContainer> ready() async {
      final c = container();
      signIn('u1');
      await _settle();
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      log.clear();
      return c;
    }

    test(
      'the server chooses first, then the phone clears and re-syncs',
      () async {
        final c = await ready();
        onboard = () async {
          log.add('rpc');
          return 'hh-2';
        };

        await c.read(sessionControllerProvider.notifier).switchHousehold(
          () async {
            log.add('choose');
            return 'hh-2';
          },
        );
        await _settle();

        expect(log, [
          'choose',
          'disconnect',
          'refresh',
          'disconnectAndClear',
          'rpc',
          'refresh',
          'connect',
          'waitForFirstSync',
          'ensureDefaultBook',
        ]);
        expect(c.read(currentHouseholdIdProvider), 'hh-2');
        expect(cache.values, {'u1': 'hh-2'});
      },
    );

    test('writes still queued refuse the switch and change nothing', () async {
      final c = await ready();
      db.pending = true;

      await expectLater(
        c.read(sessionControllerProvider.notifier).switchHousehold(() async {
          log.add('choose');
          return 'hh-2';
        }),
        throwsA(isA<PendingUploadsException>()),
      );

      expect(log, isEmpty, reason: 'nothing asked of the server or the db');
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      expect(cache.values, {'u1': 'hh-1'});
    });

    test('a refused choice is rethrown and the phone stays put', () async {
      final c = await ready();

      await expectLater(
        c
            .read(sessionControllerProvider.notifier)
            .switchHousehold(
              () async => throw Exception('You already have a household'),
            ),
        throwsA(isA<Exception>()),
      );

      expect(log, isNot(contains('disconnectAndClear')));
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });

    test('a failed move lands as an error whose retry finishes it', () async {
      final c = await ready();
      onboard = () async => throw Exception('network down');

      await c
          .read(sessionControllerProvider.notifier)
          .switchHousehold(() async => 'hh-2');
      await _settle();

      expect(c.read(sessionControllerProvider), isA<SessionError>());
      expect(cache.values, isEmpty, reason: 'retry must take the full path');

      onboard = () async => 'hh-2';
      await c.read(sessionControllerProvider.notifier).retry();
      await _settle();
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('a token naming another household moves the phone', () async {
      final c = await ready();
      onboard = () async => 'hh-2';

      final moved = _memberSession('u1', 'm2', householdId: 'hh-2');
      when(() => auth.currentSession).thenReturn(moved);
      authEvents.add(AuthState(AuthChangeEvent.tokenRefreshed, moved));
      await _settle();

      expect(log, contains('disconnectAndClear'));
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('a household that shares a cookbook files recipes there', () async {
      final c = await ready();
      expect(c.read(currentCookbookIdProvider), 'hh-1', reason: 'its own');
      onboard = () async => 'hh-2';
      db.cookbook = 'hh-1';

      await c
          .read(sessionControllerProvider.notifier)
          .switchHousehold(() async => 'hh-2');
      await _settle();

      expect(c.read(currentHouseholdIdProvider), 'hh-2');
      expect(c.read(currentCookbookIdProvider), 'hh-1');
    });

    test('a token naming the same household is a routine refresh', () async {
      final c = await ready();

      final same = _memberSession('u1', 'm1', householdId: 'hh-1');
      authEvents.add(AuthState(AuthChangeEvent.tokenRefreshed, same));
      await _settle();

      expect(log, isEmpty);
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });
  });

  group('following a move', () {
    /// A ready phone in hh-1, signed in as member m1 there.
    Future<ProviderContainer> ready() async {
      final c = container();
      final session = _memberSession('u1', 'm1', householdId: 'hh-1');
      when(() => auth.currentSession).thenReturn(session);
      authEvents.add(AuthState(AuthChangeEvent.signedIn, session));
      await _settle();
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      onboard = () async {
        log.add('rpc');
        return 'hh-2';
      };
      log.clear();
      return c;
    }

    /// The next refresh returns a token naming [home].
    void nextTokenNames(String home) {
      when(() => auth.refreshSession()).thenAnswer((_) async {
        log.add('refresh');
        when(
          () => auth.currentSession,
        ).thenReturn(_memberSession('u1', 'm9', householdId: home));
        return AuthResponse();
      });
    }

    /// A token naming [home] arrives, as a refresh does after a move made
    /// on another phone.
    void tokenArrives(String home) {
      final session = _memberSession('u1', 'm9', householdId: home);
      when(() => auth.currentSession).thenReturn(session);
      authEvents.add(AuthState(AuthChangeEvent.tokenRefreshed, session));
    }

    /// From a token in hand naming hh-2: the queue is up, so a fresh token,
    /// the clear, and the new home's first sync.
    const followed = [
      'refresh',
      'disconnectAndClear',
      'rpc',
      'refresh',
      'connect',
      'waitForFirstSync',
      'ensureDefaultBook',
    ];

    SessionState stateOf(ProviderContainer c) =>
        c.read(sessionControllerProvider);

    test('the roster row saying you live elsewhere asks for a token, and '
        'follows the home it names', () async {
      final c = await ready();
      expect(db.watchedMembers, ['m1'], reason: 'its own row, by the claim');
      nextTokenNames('hh-2');

      db.rosterRow(here: 0);
      await _settle();

      expect(log, ['refresh', 'disconnect', ...followed]);
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
      expect(cache.values, {'u1': 'hh-2'});
      expect(db.watchedMembers, ['m1', 'm9'], reason: 'the new home’s row');
    });

    test('lives_in naming another home is the same signal', () async {
      final c = await ready();
      nextTokenNames('hh-2');

      db.rosterRow(here: 1, livesIn: 'hh-2');
      await _settle();

      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('a token still naming this home changes nothing: the sign-in keeps '
        'its own choice (0062), and one row asks once', () async {
      final c = await ready();
      nextTokenNames('hh-1');

      db.rosterRow(here: 0);
      await _settle();
      expect(log, ['refresh']);

      db.rosterRow(here: 0);
      await _settle();
      expect(log, ['refresh'], reason: 'the same row again');

      db.rosterRow(here: 0, updatedAt: 't2');
      await _settle();
      expect(log, ['refresh', 'refresh'], reason: 'a changed row asks again');
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });

    test('a roster row saying here asks nothing', () async {
      final c = await ready();

      db
        ..rosterRow(here: 1)
        // Synced before 0062: no here at all.
        ..rosterRow(updatedAt: 't2');
      await _settle();

      expect(log, isEmpty);
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });

    test('a token naming another home stops syncing down and uploads the '
        'queue before anything is cleared', () async {
      final c = await ready();
      db.pending = true;

      tokenArrives('hh-2');
      await _settle();

      expect(log, ['disconnect', 'upload', ...followed]);
      expect(db.pending, isFalse);
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('offline with a queue: the phone keeps its home, clears nothing, '
        'syncs nothing in, and follows once the queue is up', () async {
      final c = await ready();
      final server = connector as _FakeConnector;
      db.pending = true;
      server.offline = true;

      tokenArrives('hh-2');
      await _settle();

      expect(log, ['disconnect', 'upload']);
      expect(
        stateOf(c),
        isA<SessionReady>().having(
          (s) => s.session.householdId,
          'home',
          'hh-1',
        ),
      );
      expect(db.pending, isTrue, reason: 'nothing queued is lost');
      expect(cache.values, {'u1': 'hh-1'});
      expect(
        c.read(followUploadFailingProvider),
        isNotNull,
        reason: 'the sync-health stall clock runs while PowerSync is off',
      );

      // "Try now" while still offline tries the follow, never a plain
      // connect, which would sync the new home in beside this one.
      await c.read(sessionControllerProvider.notifier).reconnect();
      await _settle();
      expect(log, ['disconnect', 'upload', 'disconnect', 'upload']);

      server.offline = false;
      await c.read(sessionControllerProvider.notifier).reconnect();
      await _settle();

      expect(log.skip(4), ['disconnect', 'upload', ...followed]);
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
      expect(c.read(followUploadFailingProvider), isNull);
    });

    test('an owed follow tries again on its own', () async {
      retryAfter = Duration.zero;
      final c = await ready();
      final server = connector as _FakeConnector;
      db.pending = true;
      server.offline = true;

      tokenArrives('hh-2');
      await _settle();
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      expect(log, isNot(contains('disconnectAndClear')));

      server.offline = false;
      await _settle();
      await _settle();

      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('offline with nothing queued: nothing is cleared until a fresh token '
        'proves the phone online', () async {
      final c = await ready();
      when(
        () => auth.refreshSession(),
      ).thenThrow(AuthRetryableFetchException(message: 'Failed host lookup'));

      tokenArrives('hh-2');
      await _settle();

      expect(log, ['disconnect']);
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      expect(cache.values, {'u1': 'hh-1'});
    });

    test('an offline relaunch whose token names another home shows the '
        'cached one without syncing the new one in', () async {
      cache.values['u1'] = 'hh-1';
      db.pending = true;
      final server = connector as _FakeConnector..offline = true;
      when(
        () => auth.currentSession,
      ).thenReturn(_memberSession('u1', 'm9', householdId: 'hh-2'));
      onboard = () async {
        log.add('rpc');
        return 'hh-2';
      };

      final c = container();
      await _settle();

      expect(c.read(currentHouseholdIdProvider), 'hh-1');
      expect(log, ['disconnect', 'upload']);

      server.offline = false;
      await c.read(sessionControllerProvider.notifier).reconnect();
      await _settle();
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
      expect(db.pending, isFalse);
    });

    // 0062's RLS trusts the claim, so a write made in the old home and
    // uploaded under a token naming the new one is refused there; 0063's
    // household RLS lands it (the test above).
    test('a refused upload is dropped and reported, and the follow goes '
        'on', () async {
      final drops = _RecordingDrops();
      connector = AnsiConnector.withTarget(_RefusingTarget(), onDropped: drops);
      final c = await ready();
      db.pending = true;

      tokenArrives('hh-2');
      await _settle();

      expect(drops.writes.single.code, '42501');
      expect(drops.writes.single.rowId, 'b9');
      expect(c.read(currentHouseholdIdProvider), 'hh-2');
    });

    test('moved back before following: nothing is owed and this home syncs '
        'again', () async {
      final c = await ready();
      final server = connector as _FakeConnector;
      db.pending = true;
      server.offline = true;
      tokenArrives('hh-2');
      await _settle();
      expect(log, ['disconnect', 'upload']);

      tokenArrives('hh-1');
      await _settle();
      expect(log, ['disconnect', 'upload', 'connect']);

      server.offline = false;
      await c.read(sessionControllerProvider.notifier).reconnect();
      await _settle();
      expect(log.skip(3), [
        'disconnect',
        'connect',
      ], reason: 'an ordinary reconnect, with no follow owed');
      expect(c.read(currentHouseholdIdProvider), 'hh-1');
    });
  });

  group('auth stream errors (offline refresh)', () {
    /// Runs [body] in a guarded zone, as `bootstrap.dart` runs the app, and
    /// returns what escaped to the zone's handler.
    Future<List<Object>> inGuardedZone(Future<void> Function() body) async {
      final uncaught = <Object>[];
      final done = Completer<void>();
      unawaited(
        runZonedGuarded(() async {
          await body();
          done.complete();
        }, (error, _) => uncaught.add(error)),
      );
      await done.future;
      return uncaught;
    }

    AuthRetryableFetchException offline() => AuthRetryableFetchException(
      message:
          'ClientException with SocketException: Failed host lookup, '
          'uri=https://example.supabase.co/auth/v1/token'
          '?grant_type=refresh_token',
    );

    test('a retryable refresh error is noted: nothing escapes, the session '
        'and the member id stand', () async {
      cache.values['u1'] = 'hh-1';
      late ProviderContainer c;
      late SessionState before;
      late String? memberBefore;

      final uncaught = await inGuardedZone(() async {
        c = container()..listen(currentMemberIdProvider, (_, _) {});
        final session = _memberSession('u1', 'm1');
        when(() => auth.currentSession).thenReturn(session);
        authEvents.add(AuthState(AuthChangeEvent.signedIn, session));
        await _settle();
        before = c.read(sessionControllerProvider);
        memberBefore = c.read(currentMemberIdProvider);

        // What gotrue's `_doRefresh` does offline: keep the session, put the
        // failure on the stream.
        authEvents
          ..addError(offline())
          ..addError(offline());
        await _settle();
      });

      expect(before, isA<SessionReady>());
      expect(memberBefore, 'm1');
      expect(uncaught, isEmpty, reason: 'offline must not reach the zone');
      expect(crashes.reported, isEmpty, reason: 'offline is not a crash');
      expect(crashes.noted, isNotEmpty);
      expect(crashes.noted, everyElement(isA<AuthRetryableFetchException>()));
      expect(
        c.read(sessionControllerProvider),
        isA<SessionReady>().having((s) => s.session, 'session', (
          userId: 'u1',
          householdId: 'hh-1',
        )),
      );
      expect(
        c.read(currentMemberIdProvider),
        'm1',
        reason: 'a dropped error must not reset who "I" am on this phone',
      );
      expect(log, isNot(contains('disconnectAndClear')));
    });

    test('a non-retryable error is still reported', () async {
      cache.values['u1'] = 'hh-1';
      late ProviderContainer c;
      final uncaught = await inGuardedZone(() async {
        c = container();
        signIn('u1');
        await _settle();
        authEvents.addError(const AuthException('an actual bug'));
        await _settle();
      });

      expect(uncaught, isEmpty);
      expect(
        crashes.reported,
        contains(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'an '
                'actual bug',
          ),
        ),
      );
      expect(crashes.noted, isEmpty);
      expect(c.read(sessionControllerProvider), isA<SessionReady>());
    });

    test('an expired session still signs out, after offline errors', () async {
      cache.values['u1'] = 'hh-1';
      late ProviderContainer c;
      final uncaught = await inGuardedZone(() async {
        c = container()..listen(currentMemberIdProvider, (_, _) {});
        final session = _memberSession('u1', 'm1');
        when(() => auth.currentSession).thenReturn(session);
        authEvents.add(AuthState(AuthChangeEvent.signedIn, session));
        await _settle();
        authEvents.addError(offline());
        await _settle();
        // gotrue on a revoked or expired refresh token: the session goes and
        // a signedOut EVENT, not an error, says so.
        signOutEvent();
        await _settle();
      });

      expect(uncaught, isEmpty);
      expect(c.read(sessionControllerProvider), isA<SessionSignedOut>());
      expect(log, contains('disconnectAndClear'));
      expect(cache.values, isEmpty);
      expect(c.read(currentMemberIdProvider), isNull);
    });
  });
}
