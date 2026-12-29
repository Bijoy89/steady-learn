import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/sync/mutation_queue.dart';
import '../domain/lesson_progress.dart';

class ProgressRepository {
  ProgressRepository(this._db, this._queue);

  final AppDatabase _db;
  final MutationQueue _queue;

  Stream<Map<String, LessonProgress>> watchCourse(String courseId) =>
      _db.watch({Tables.progress, Tables.lessons}, () async {
        final rows = await _db.query(
          'SELECT p.* FROM progress p JOIN lessons l ON l.id = p.lesson_id '
          'WHERE l.course_id = ?',
          [courseId],
        );
        return {
          for (final row in rows)
            row['lesson_id']! as String: LessonProgress.fromRow(row),
        };
      });

  Stream<ResumeTarget?> watchResumeTarget() => _db.watch(
    {Tables.progress, Tables.lessons, Tables.enrollments, Tables.courses},
    () async {
      final rows = await _db.query('''
        SELECT l.id AS lesson_id, l.payload, p.position_seconds,
          c.title AS course_title
        FROM progress p
        JOIN lessons l ON l.id = p.lesson_id
        JOIN courses c ON c.id = l.course_id
        JOIN enrollments e ON e.course_id = c.id
        WHERE p.status = 'in_progress'
        ORDER BY p.client_updated_at DESC LIMIT 1''');
      if (rows.isEmpty) return null;
      final row = rows.first;
      final lesson = jsonDecode(row['payload']! as String) as Map;
      return ResumeTarget(
        lessonId: row['lesson_id']! as String,
        lessonTitle: lesson['title'] as String,
        courseTitle: row['course_title']! as String,
        positionSeconds: row['position_seconds']! as int,
      );
    },
  );

  Future<LessonProgress?> find(String lessonId) async {
    final rows = await _db.query('SELECT * FROM progress WHERE lesson_id = ?', [
      lessonId,
    ]);
    return rows.isEmpty ? null : LessonProgress.fromRow(rows.first);
  }

  Future<void> save({
    required String lessonId,
    required int positionSeconds,
    bool isCompleted = false,
  }) => _queue.record({Tables.progress}, (txn) async {
    final rows = await txn.query(
      Tables.progress,
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
    );
    final existing = rows.firstOrNull;
    final completed = isCompleted || existing?['status'] == 'completed';
    final updatedAt = _utcNow();

    await txn.insert(Tables.progress, {
      'lesson_id': lessonId,
      'id': existing?['id'] ?? 'local-$lessonId',
      'position_seconds': positionSeconds,
      'status': completed ? 'completed' : 'in_progress',
      'client_updated_at': updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await MutationQueue.enqueue(
      txn,
      type: MutationTypes.progressUpsert,
      entityKey: 'progress:$lessonId',
      data: {
        'lessonId': lessonId,
        'positionSeconds': positionSeconds,
        if (completed) 'completed': true,
        'clientUpdatedAt': updatedAt,
      },
    );
  });

  static String _utcNow() => DateTime.fromMillisecondsSinceEpoch(
    DateTime.now().millisecondsSinceEpoch,
    isUtc: true,
  ).toIso8601String();
}

final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => ProgressRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(mutationQueueProvider),
  ),
);

final courseProgressProvider = StreamProvider.autoDispose
    .family<Map<String, LessonProgress>, String>(
      (ref, courseId) =>
          ref.watch(progressRepositoryProvider).watchCourse(courseId),
    );

final resumeTargetProvider = StreamProvider.autoDispose<ResumeTarget?>(
  (ref) => ref.watch(progressRepositoryProvider).watchResumeTarget(),
);
