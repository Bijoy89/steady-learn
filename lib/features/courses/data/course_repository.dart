import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/sync/mutation_queue.dart';
import '../../../core/sync/record_store.dart';
import '../domain/course.dart';
import '../domain/lesson.dart';

class CourseRepository {
  CourseRepository(this._db, this._queue, this._api);

  static const _maxPages = 20;
  static const _overviewTables = {
    Tables.courses,
    Tables.lessons,
    Tables.enrollments,
    Tables.bookmarks,
    Tables.progress,
  };
  static const _overviewSql = '''
    SELECT c.payload,
      e.course_id IS NOT NULL AS is_enrolled,
      b.course_id IS NOT NULL AS is_bookmarked,
      (SELECT COUNT(*) FROM lessons l WHERE l.course_id = c.id) AS known,
      (SELECT COUNT(*) FROM lessons l
        JOIN progress p ON p.lesson_id = l.id
        WHERE l.course_id = c.id AND p.status = 'completed') AS completed
    FROM courses c
    LEFT JOIN enrollments e ON e.course_id = c.id
    LEFT JOIN bookmarks b ON b.course_id = c.id
  ''';

  final AppDatabase _db;
  final MutationQueue _queue;
  final ApiClient _api;

  Stream<List<CourseOverview>> watchCatalog() =>
      _watch("$_overviewSql WHERE c.status = 'published' ORDER BY c.title");

  Stream<List<CourseOverview>> watchEnrolled() =>
      _watch('$_overviewSql WHERE e.course_id IS NOT NULL ORDER BY c.title');

  Stream<CourseOverview?> watchCourse(String id) => _watch(
    '$_overviewSql WHERE c.id = ?',
    [id],
  ).map((courses) => courses.isEmpty ? null : courses.first);

  Stream<List<Lesson>> watchLessons(String courseId) =>
      _db.watch({Tables.lessons}, () async {
        final rows = await _db.query(
          'SELECT payload FROM lessons WHERE course_id = ? ORDER BY position',
          [courseId],
        );
        return rows.map(_toLesson).toList();
      });

  Stream<Lesson?> watchLesson(String id) =>
      _db.watch({Tables.lessons}, () async {
        final rows = await _db.query(
          'SELECT payload FROM lessons WHERE id = ?',
          [id],
        );
        return rows.isEmpty ? null : _toLesson(rows.first);
      });

  Future<void> refreshCatalog() async {
    for (var page = 1; page <= _maxPages; page++) {
      final result = await _api.getPage(
        ApiEndpoints.courses,
        query: {'page': page, 'limit': 100},
      );
      await _db.write({Tables.courses}, (txn) async {
        for (final record in result.items) {
          await RecordStore.upsert(txn, 'course', record);
        }
      });
      if (!result.hasNext) return;
    }
  }

  Future<void> refreshLessons(String courseId) async {
    final records = <Json>[];
    for (var page = 1; page <= _maxPages; page++) {
      final result = await _api.getPage(
        ApiEndpoints.courseLessons(courseId),
        query: page == 1 ? null : {'page': page},
      );
      records.addAll(result.items);
      if (!result.hasNext) break;
    }
    await _db.write({Tables.lessons}, (txn) async {
      await txn.delete(
        Tables.lessons,
        where: 'course_id = ?',
        whereArgs: [courseId],
      );
      for (final record in records) {
        await RecordStore.upsert(txn, 'lesson', record);
      }
    });
  }

  Future<void> setBookmarked(String courseId, {required bool value}) =>
      _queue.record({Tables.bookmarks}, (txn) async {
        if (value) {
          await _link(txn, Tables.bookmarks, courseId);
        } else {
          await RecordStore.removeByKey(txn, 'bookmark', courseId);
        }
        await MutationQueue.enqueue(
          txn,
          type: value
              ? MutationTypes.bookmarkUpsert
              : MutationTypes.bookmarkDelete,
          entityKey: 'bookmark:$courseId',
          data: {'courseId': courseId},
        );
      });

  Future<void> enrollFree(String courseId) =>
      _queue.record({Tables.enrollments}, (txn) async {
        await _link(txn, Tables.enrollments, courseId);
        await MutationQueue.enqueue(
          txn,
          type: MutationTypes.enrollmentUpsert,
          entityKey: 'enrollment:$courseId',
          data: {'courseId': courseId},
        );
      });

  static Future<void> _link(Transaction txn, String table, String courseId) =>
      txn.insert(table, {
        'course_id': courseId,
        'id': 'local-$courseId',
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Stream<List<CourseOverview>> _watch(String sql, [List<Object?>? arguments]) =>
      _db.watch(_overviewTables, () async {
        final rows = await _db.query(sql, arguments);
        return rows.map(_toOverview).toList();
      });

  static CourseOverview _toOverview(Map<String, Object?> row) => CourseOverview(
    course: Course.fromJson(jsonDecode(row['payload']! as String) as Json),
    isEnrolled: row['is_enrolled'] == 1,
    isBookmarked: row['is_bookmarked'] == 1,
    completedLessons: row['completed']! as int,
    knownLessons: row['known']! as int,
  );

  static Lesson _toLesson(Map<String, Object?> row) =>
      Lesson.fromJson(jsonDecode(row['payload']! as String) as Json);
}

final courseRepositoryProvider = Provider<CourseRepository>(
  (ref) => CourseRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(mutationQueueProvider),
    ref.watch(apiClientProvider),
  ),
);

final catalogProvider = StreamProvider.autoDispose<List<CourseOverview>>(
  (ref) => ref.watch(courseRepositoryProvider).watchCatalog(),
);

final enrolledCoursesProvider =
    StreamProvider.autoDispose<List<CourseOverview>>(
      (ref) => ref.watch(courseRepositoryProvider).watchEnrolled(),
    );

final courseProvider = StreamProvider.autoDispose
    .family<CourseOverview?, String>(
      (ref, id) => ref.watch(courseRepositoryProvider).watchCourse(id),
    );

final lessonsProvider = StreamProvider.autoDispose.family<List<Lesson>, String>(
  (ref, courseId) => ref.watch(courseRepositoryProvider).watchLessons(courseId),
);

final lessonProvider = StreamProvider.autoDispose.family<Lesson?, String>(
  (ref, id) => ref.watch(courseRepositoryProvider).watchLesson(id),
);
