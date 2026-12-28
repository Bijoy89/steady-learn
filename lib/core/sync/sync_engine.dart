import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../network/api_exception.dart';
import '../storage/app_database.dart';
import 'mutation_queue.dart';
import 'record_store.dart';
import 'sync_remote.dart';

class SyncEngine {
  SyncEngine(this._db, this._queue, this._remote);

  static const cursorKey = 'sync_cursor';
  static const _uuid = Uuid();
  static const _syncedTables = {
    Tables.courses,
    Tables.lessons,
    Tables.enrollments,
    Tables.progress,
    Tables.notes,
    Tables.bookmarks,
    Tables.mutations,
    Tables.syncIssues,
    Tables.meta,
  };

  final AppDatabase _db;
  final MutationQueue _queue;
  final SyncRemote _remote;

  Future<void>? _running;
  bool _runAgain = false;

  Future<void> run() {
    final running = _running;
    if (running != null) {
      _runAgain = true;
      return running;
    }
    return _running = _runRounds().whenComplete(() {
      _running = null;
    });
  }

  Future<void> waitUntilIdle() async {
    try {
      await _running;
    } on Object {}
  }

  Future<void> _runRounds() async {
    do {
      _runAgain = false;
      await _push();
      await _pull();
    } while (_runAgain);
  }

  Future<void> _push() async {
    while (true) {
      final batch = await _queue.nextBatch();
      if (batch.isEmpty) return;

      await _queue.markSent(batch);
      final results = await _send(batch);
      final byId = {for (final mutation in batch) mutation.id: mutation};
      var handled = 0;

      await _db.write(_syncedTables, (txn) async {
        for (final result in results) {
          final mutation = byId[result.mutationId];
          if (mutation == null) continue;
          handled++;
          await _applyResult(txn, mutation, result);
        }
      });
      if (handled == 0) return;
    }
  }

  Future<List<PushResult>> _send(List<PendingMutation> batch) async {
    try {
      return await _remote.push(batch);
    } on ApiException catch (error) {
      if (error.statusCode != 422) rethrow;
      if (batch.length == 1) {
        return [
          PushResult(
            mutationId: batch.first.id,
            status: PushStatus.rejected,
            errorCode: error.code,
            errorMessage: error.message,
          ),
        ];
      }
      return [
        for (final mutation in batch) ...await _send([mutation]),
      ];
    }
  }

  Future<void> _applyResult(
    Transaction txn,
    PendingMutation mutation,
    PushResult result,
  ) async {
    await txn.delete(
      Tables.mutations,
      where: 'mutation_id = ?',
      whereArgs: [mutation.id],
    );
    switch (result.status) {
      case PushStatus.applied:
        await _onApplied(txn, mutation, result.record);
      case PushStatus.conflict:
        await _onConflict(txn, mutation, result.record);
      case PushStatus.rejected:
        await _onRejected(txn, mutation, result);
    }
  }

  Future<void> _onApplied(
    Transaction txn,
    PendingMutation mutation,
    Map<String, dynamic>? record,
  ) async {
    if (record == null || mutation.isDelete) return;
    final pending = await MutationQueue.pendingKeys(txn);
    if (!pending.contains(mutation.entityKey)) {
      await RecordStore.upsert(txn, mutation.entity, record);
      return;
    }

    if (mutation.entity == 'note') {
      await txn.update(
        Tables.notes,
        {'rev': record['rev']},
        where: 'id = ?',
        whereArgs: [mutation.entityId],
      );
      await txn.update(
        Tables.mutations,
        {'base_rev': record['rev']},
        where: 'entity_key = ?',
        whereArgs: [mutation.entityKey],
      );
    }
  }

  Future<void> _onConflict(
    Transaction txn,
    PendingMutation mutation,
    Map<String, dynamic>? record,
  ) async {
    if (mutation.type == MutationTypes.noteUpsert) {
      await _keepBothNotes(txn, mutation, record);
      return;
    }
    if (record != null) {
      await RecordStore.upsert(txn, mutation.entity, record);
    }
  }

  Future<void> _keepBothNotes(
    Transaction txn,
    PendingMutation mutation,
    Map<String, dynamic>? record,
  ) async {
    final id = mutation.entityId;
    final rows = await txn.query(
      Tables.notes,
      where: 'id = ?',
      whereArgs: [id],
    );
    await txn.delete(
      Tables.mutations,
      where: 'entity_key = ?',
      whereArgs: [mutation.entityKey],
    );
    await RecordStore.removeByKey(txn, 'note', id);
    if (record != null) await RecordStore.upsert(txn, 'note', record);

    if (rows.isEmpty || rows.first['body'] == record?['body']) return;
    final local = rows.first;
    final copyId = _uuid.v4();
    await txn.insert(Tables.notes, {...local, 'id': copyId, 'rev': null});
    await MutationQueue.enqueue(
      txn,
      type: MutationTypes.noteUpsert,
      entityKey: 'note:$copyId',
      data: {
        'id': copyId,
        'lessonId': local['lesson_id'],
        'body': local['body'],
        'atSeconds': local['at_seconds'],
      },
    );
  }

  Future<void> _onRejected(
    Transaction txn,
    PendingMutation mutation,
    PushResult result,
  ) async {
    if (mutation.isDelete && result.errorCode == ErrorCodes.notFound) return;

    await txn.insert(Tables.syncIssues, {
      'message': result.errorMessage ?? 'A change could not be saved.',
      'detail': mutation.data['body'],
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await RecordStore.removeByKey(txn, mutation.entity, mutation.entityId);
    await AppDatabase.putMeta(txn, cursorKey, null);
  }

  Future<void> _pull() async {
    var cursor = await _db.readMeta(cursorKey);
    while (true) {
      final PullPage page;
      try {
        page = await _remote.pull(cursor);
      } on ApiException catch (error) {
        if (error.code != ErrorCodes.invalidCursor || cursor == null) rethrow;
        cursor = null;
        continue;
      }

      final isFromScratch = cursor == null;
      await _db.write(_syncedTables, (txn) async {
        final pending = await MutationQueue.pendingKeys(txn);
        if (isFromScratch) await _clearPersonalRecords(txn, pending);
        for (final change in page.changes) {
          await _applyChange(txn, change, pending);
        }
        await AppDatabase.putMeta(txn, cursorKey, page.cursor);
      });
      cursor = page.cursor;
      if (!page.hasMore) return;
    }
  }

  Future<void> _applyChange(
    Transaction txn,
    SyncChange change,
    Set<String> pending,
  ) async {
    if (change.isDelete) {
      await RecordStore.removeById(txn, change.entity, change.id, pending);
      return;
    }
    final record = change.record;
    if (record == null) return;
    final key = RecordStore.entityKey(change.entity, record);
    if (pending.contains(key)) return;
    await RecordStore.upsert(txn, change.entity, record);
  }

  Future<void> _clearPersonalRecords(
    Transaction txn,
    Set<String> pending,
  ) async {
    const keyColumns = {
      'enrollment': (Tables.enrollments, 'course_id'),
      'progress': (Tables.progress, 'lesson_id'),
      'note': (Tables.notes, 'id'),
      'bookmark': (Tables.bookmarks, 'course_id'),
    };
    for (final MapEntry(key: entity, value: (table, column))
        in keyColumns.entries) {
      final rows = await txn.query(table, columns: [column]);
      for (final row in rows) {
        final key = row[column]! as String;
        if (pending.contains('$entity:$key')) continue;
        await RecordStore.removeByKey(txn, entity, key);
      }
    }
  }
}

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => SyncEngine(
    ref.watch(appDatabaseProvider),
    ref.watch(mutationQueueProvider),
    ref.watch(syncRemoteProvider),
  ),
);
