/// [FeastRunRepository] over the server: three functions called directly
/// (`feast_planning`, `feast_plan_start`, `feast_plan_reply`) and a Realtime
/// doorbell on the feast's runs. Nothing here waits on sync, and nothing is
/// queued: a call that cannot reach the server says so
/// ([FeastUnreachable]) and the screen tries again.
///
/// The Week's badge is the one hint read from the local, synced `feast_run`
/// row (`watchBadge`); local tables are views, so it is read, never
/// written.
library;

import 'dart:async';

import 'package:sqlite_async/sqlite_async.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/feast_run.dart';

/// How long a call may take before it counts as unreachable.
const feastCallDeadline = Duration(seconds: 10);

/// The codes the functions refuse a call with; anything else is the server
/// not answering as it should, and is tried again.
const _refusals = {'42501', '22023'};

/// One function call: [fn] with [params], answering its JSON.
typedef FeastRpc =
    Future<Object?> Function(String fn, Map<String, Object?> params);

/// The doorbell for one feast: a stream of [FeastBell].
typedef FeastDoorbell = Stream<FeastBell> Function(String feastId);

class RemoteFeastRunRepository implements FeastRunRepository {
  RemoteFeastRunRepository({
    required FeastRpc rpc,
    required FeastDoorbell doorbell,
    required SqliteConnection db,
    required Future<String> Function() device,
  }) : _rpc = rpc,
       _doorbell = doorbell,
       _db = db,
       _device = device;

  /// Wired to [client]: its PostgREST calls and its Realtime channels.
  factory RemoteFeastRunRepository.supabase(
    SupabaseClient client, {
    required SqliteConnection db,
    required Future<String> Function() device,
  }) => RemoteFeastRunRepository(
    rpc: (fn, params) => client.rpc<Object?>(fn, params: params),
    doorbell: (feastId) => supabaseDoorbell(client, feastId),
    db: db,
    device: device,
  );

  final FeastRpc _rpc;
  final FeastDoorbell _doorbell;
  final SqliteConnection _db;
  final Future<String> Function() _device;

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _rpc(fn, params).timeout(feastCallDeadline);
    } on PostgrestException catch (e) {
      if (_refusals.contains(e.code)) {
        throw FeastRefused(e.code ?? '', e.message);
      }
      throw FeastUnreachable(e);
    } on Object catch (e) {
      // No network, no answer in time, a socket closed: none says anything
      // about the feast.
      throw FeastUnreachable(e);
    }
  }

  T _answer<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException catch (e) {
      throw FeastUnreachable(e);
    }
  }

  @override
  Future<FeastPlanningRead> read(
    String feastId, {
    bool withPlan = false,
  }) async {
    final json = await _call('feast_planning', {
      'p_feast': feastId,
      'p_with_plan': withPlan,
    });
    return _answer(() => FeastPlanningRead.fromJson(feastId, json));
  }

  @override
  Future<FeastStartOutcome> start(
    FeastRunRequest request, {
    required String runId,
    required FeastStartMode mode,
    String? replace,
  }) async {
    final device = await _device();
    final json = await _call('feast_plan_start', {
      'p_feast': request.feastId,
      'p_run': runId,
      'p_mode': mode.wire,
      'p_fingerprint': request.fingerprint,
      'p_inputs': request.inputs,
      'p_dishes': [
        for (final d in request.dishes)
          {
            'dish': d.dish,
            'title': d.title,
            'recipe_id': d.recipeId,
            'payload': d.payload,
          },
      ],
      'p_replace': replace,
      'p_device': device,
    });
    return _answer(() => FeastStartOutcome.fromJson(json));
  }

  @override
  Future<FeastReplyOutcome> reply(
    String runId,
    FeastReplyKind kind, {
    required String replyId,
    String? toolUseId,
    String? answer,
    int? round,
  }) async {
    final device = await _device();
    final json = await _call('feast_plan_reply', {
      'p_run': runId,
      'p_reply': replyId,
      'p_kind': kind.wire,
      'p_tool_use_id': toolUseId,
      'p_answer': answer,
      'p_round': round,
      'p_device': device,
    });
    return _answer(() => FeastReplyOutcome.fromJson(json));
  }

  @override
  Stream<FeastBell> changes(String feastId) => _doorbell(feastId);

  @override
  Stream<FeastRunStatus?> watchBadge(String feastId) => _db
      .watch(
        'SELECT status FROM feast_run WHERE feast_id = ? '
        "AND deleted_at IS NULL AND status IS NOT 'replaced' "
        'ORDER BY created_at DESC, id DESC LIMIT 1',
        parameters: [feastId],
      )
      .map(
        (rows) => rows.isEmpty
            ? null
            : FeastRunStatus.parse(rows.first['status'] as String?),
      )
      .distinct();

  @override
  Stream<FeastPlanningHint?> watchAnyPlanning() => _db
      .watch(
        // One column from each table, so a change to either re-fires it.
        'SELECT r.feast_id, f.name, f.updated_at FROM feast_run r '
        'JOIN feast f ON f.id = r.feast_id '
        'WHERE r.deleted_at IS NULL AND f.deleted_at IS NULL '
        "AND r.status IN ('queued', 'recipes', 'planning', 'asking') "
        'ORDER BY r.created_at DESC LIMIT 1',
      )
      .map(
        (rows) => rows.isEmpty
            ? null
            : FeastPlanningHint(
                feastId: rows.first['feast_id'] as String,
                name: (rows.first['name'] as String?) ?? 'A feast',
              ),
      );
}

/// A Realtime channel on [feastId]'s runs: each change is a ring, and the
/// channel's state comes through as [FeastBell.subscribed] (first join and
/// every rejoin) and [FeastBell.lost]. The change's payload is never read:
/// a ring means *read again*. The channel is removed when the stream is no
/// longer listened to.
Stream<FeastBell> supabaseDoorbell(SupabaseClient client, String feastId) {
  late final StreamController<FeastBell> out;
  RealtimeChannel? channel;
  out = StreamController<FeastBell>(
    onListen: () {
      channel = client
          .channel('feast-run:$feastId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'feast_run',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'feast_id',
              value: feastId,
            ),
            callback: (_) {
              if (!out.isClosed) out.add(FeastBell.ring);
            },
          )
          .subscribe((status, _) {
            if (out.isClosed) return;
            out.add(
              status == RealtimeSubscribeStatus.subscribed
                  ? FeastBell.subscribed
                  : FeastBell.lost,
            );
          });
    },
    onCancel: () async {
      final c = channel;
      channel = null;
      if (c != null) await client.removeChannel(c);
    },
  );
  return out.stream;
}
