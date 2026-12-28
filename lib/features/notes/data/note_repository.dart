import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/sync/mutation_queue.dart';

class Note {
  const Note({
    required this.id,
    required this.lessonId,
    required this.body,
    this.atSeconds,
    this.rev,
  });

  factory Note.fromRow(Map<String, Object?> row) => Note(
    id: row['id']! as String,
    lessonId: row['lesson_id']! as String,
    body: row['body']! as String,
    atSeconds: row['at_seconds'] as int?,
    rev: row['rev'] as int?,
  );

  final String id;
  final String lessonId;
  final String body;

  final int? atSeconds;

  final int? rev;
}

class NoteRepository {
  NoteRepository(this._db, this._queue);

  static const _uuid = Uuid();

  final AppDatabase _db;
  final MutationQueue _queue;

  Stream<List<Note>> watchLesson(String lessonId) =>
      _db.watch({Tables.notes}, () async {
        final rows = await _db.query(
          'SELECT * FROM notes WHERE lesson_id = ? '
          'ORDER BY at_seconds IS NULL, at_seconds, updated_at',
          [lessonId],
        );
        return rows.map(Note.fromRow).toList();
      });

  Future<void> create({
    required String lessonId,
    required String body,
    int? atSeconds,
  }) {
    final id = _uuid.v4();
    return _queue.record({Tables.notes}, (txn) async {
      await txn.insert(Tables.notes, {
        'id': id,
        'lesson_id': lessonId,
        'body': body,
        'at_seconds': atSeconds,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await MutationQueue.enqueue(
        txn,
        type: MutationTypes.noteUpsert,
        entityKey: 'note:$id',
        data: {
          'id': id,
          'lessonId': lessonId,
          'body': body,
          'atSeconds': atSeconds,
        },
      );
    });
  }

  Future<void> updateBody(Note note, String body) => _queue.record(
    {Tables.notes},
    (txn) async {
      await txn.update(
        Tables.notes,
        {'body': body, 'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ?',
        whereArgs: [note.id],
      );

      final rows = await txn.query(
        Tables.notes,
        columns: ['rev'],
        where: 'id = ?',
        whereArgs: [note.id],
      );
      await MutationQueue.enqueue(
        txn,
        type: MutationTypes.noteUpsert,
        entityKey: 'note:${note.id}',
        baseRev: rows.firstOrNull?['rev'] as int?,
        data: {
          'id': note.id,
          'lessonId': note.lessonId,
          'body': body,
          'atSeconds': note.atSeconds,
        },
      );
    },
  );

  Future<void> delete(Note note) => _queue.record({Tables.notes}, (txn) async {
    await txn.delete(Tables.notes, where: 'id = ?', whereArgs: [note.id]);
    await MutationQueue.enqueue(
      txn,
      type: MutationTypes.noteDelete,
      entityKey: 'note:${note.id}',
      baseRev: note.rev,
      data: {'id': note.id},
    );
  });
}

final noteRepositoryProvider = Provider<NoteRepository>(
  (ref) => NoteRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(mutationQueueProvider),
  ),
);

final lessonNotesProvider = StreamProvider.autoDispose
    .family<List<Note>, String>(
      (ref, lessonId) =>
          ref.watch(noteRepositoryProvider).watchLesson(lessonId),
    );
