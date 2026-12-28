import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../storage/app_database.dart';

abstract final class MutationTypes {
  static const noteUpsert = 'note.upsert';
  static const noteDelete = 'note.delete';
  static const progressUpsert = 'progress.upsert';
  static const enrollmentUpsert = 'enrollment.upsert';
  static const bookmarkUpsert = 'bookmark.upsert';
  static const bookmarkDelete = 'bookmark.delete';
}

class PendingMutation {
  const PendingMutation({
    required this.id,
    required this.type,
    required this.entityKey,
    required this.data,
    this.baseRev,
  });

  factory PendingMutation.fromRow(Map<String, Object?> row) => PendingMutation(
    id: row['mutation_id']! as String,
    type: row['type']! as String,
    entityKey: row['entity_key']! as String,
    data: jsonDecode(row['data']! as String) as Map<String, dynamic>,
    baseRev: row['base_rev'] as int?,
  );

  final String id;
  final String type;

  final String entityKey;
  final Map<String, dynamic> data;
  final int? baseRev;

  String get entity => type.split('.').first;
  bool get isDelete => type.endsWith('.delete');
  String get entityId => entityKey.split(':').last;

  Map<String, dynamic> toJson() => {
    'mutationId': id,
    'type': type,
    if (baseRev != null) 'baseRev': baseRev,
    'data': data,
  };
}

class MutationQueue {
  MutationQueue(this._db);

  static const _uuid = Uuid();

  final AppDatabase _db;
  final _added = StreamController<void>.broadcast();

  Stream<void> get onAdded => _added.stream;

  Future<void> record(
    Set<String> tables,
    Future<void> Function(Transaction txn) action,
  ) async {
    await _db.write({...tables, Tables.mutations}, action);
    _added.add(null);
  }

  static Future<void> enqueue(
    DatabaseExecutor executor, {
    required String type,
    required String entityKey,
    required Map<String, dynamic> data,
    int? baseRev,
  }) async {
    await executor.delete(
      Tables.mutations,
      where: 'entity_key = ? AND attempts = 0',
      whereArgs: [entityKey],
    );
    await executor.insert(Tables.mutations, {
      'mutation_id': _uuid.v4(),
      'type': type,
      'entity_key': entityKey,
      'data': jsonEncode(data),
      'base_rev': baseRev,
    });
  }

  static Future<Set<String>> pendingKeys(DatabaseExecutor executor) async {
    final rows = await executor.rawQuery(
      'SELECT DISTINCT entity_key FROM mutations',
    );
    return {for (final row in rows) row['entity_key']! as String};
  }

  Future<List<PendingMutation>> nextBatch({int limit = 50}) async {
    final rows = await _db.query(
      '''
      SELECT * FROM mutations
      WHERE seq IN (SELECT MIN(seq) FROM mutations GROUP BY entity_key)
      ORDER BY seq LIMIT ?''',
      [limit],
    );
    return rows.map(PendingMutation.fromRow).toList();
  }

  Future<void> markSent(List<PendingMutation> batch) =>
      _db.write({Tables.mutations}, (txn) async {
        for (final mutation in batch) {
          await txn.rawUpdate(
            'UPDATE mutations SET attempts = attempts + 1 '
            'WHERE mutation_id = ?',
            [mutation.id],
          );
        }
      });

  Stream<int> watchCount() => _db.watch({Tables.mutations}, () async {
    final rows = await _db.query('SELECT COUNT(*) AS total FROM mutations');
    return rows.first['total']! as int;
  });
}

final mutationQueueProvider = Provider<MutationQueue>(
  (ref) => MutationQueue(ref.watch(appDatabaseProvider)),
);

final pendingChangesProvider = StreamProvider<int>(
  (ref) => ref.watch(mutationQueueProvider).watchCount(),
);
