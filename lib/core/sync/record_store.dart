import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../storage/app_database.dart';

abstract final class RecordStore {
  static const _tables = {
    'course': Tables.courses,
    'lesson': Tables.lessons,
    'enrollment': Tables.enrollments,
    'progress': Tables.progress,
    'note': Tables.notes,
    'bookmark': Tables.bookmarks,
  };

  static const _keyColumns = {
    'enrollment': 'course_id',
    'progress': 'lesson_id',
    'bookmark': 'course_id',
  };

  static String _keyColumn(String entity) => _keyColumns[entity] ?? 'id';

  static String entityKey(String entity, Map<String, dynamic> record) {
    final field = switch (entity) {
      'enrollment' || 'bookmark' => 'courseId',
      'progress' => 'lessonId',
      _ => 'id',
    };
    return '$entity:${record[field]}';
  }

  static Future<void> upsert(
    DatabaseExecutor executor,
    String entity,
    Map<String, dynamic> record,
  ) async {
    final table = _tables[entity];
    if (table == null) return;
    await executor.insert(
      table,
      _toRow(entity, record),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> removeByKey(
    DatabaseExecutor executor,
    String entity,
    String key,
  ) async {
    final table = _tables[entity];
    if (table == null) return;
    await executor.delete(
      table,
      where: '${_keyColumn(entity)} = ?',
      whereArgs: [key],
    );
  }

  static Future<void> removeById(
    DatabaseExecutor executor,
    String entity,
    String id,
    Set<String> pendingKeys,
  ) async {
    final table = _tables[entity];
    if (table == null) return;
    final column = _keyColumn(entity);
    final rows = await executor.query(
      table,
      columns: [column],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final key = rows.first[column]! as String;
    if (pendingKeys.contains('$entity:$key')) return;
    await removeByKey(executor, entity, key);
  }

  static Map<String, Object?> _toRow(
    String entity,
    Map<String, dynamic> record,
  ) => switch (entity) {
    'course' => {
      'id': record['id'],
      'title': record['title'],
      'category': record['category'],
      'status': record['status'],
      'payload': jsonEncode(record),
    },
    'lesson' => {
      'id': record['id'],
      'course_id': record['courseId'],
      'position': record['position'],
      'payload': jsonEncode(record),
    },
    'progress' => {
      'lesson_id': record['lessonId'],
      'id': record['id'],
      'position_seconds': record['positionSeconds'],
      'status': record['status'],
      'client_updated_at': record['clientUpdatedAt'],
    },
    'note' => {
      'id': record['id'],
      'lesson_id': record['lessonId'],
      'body': record['body'],
      'at_seconds': record['atSeconds'],
      'rev': record['rev'],
      'updated_at': record['updatedAt'],
    },
    _ => {'course_id': record['courseId'], 'id': record['id']},
  };
}
