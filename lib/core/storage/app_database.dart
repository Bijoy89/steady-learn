import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

abstract final class Tables {
  static const courses = 'courses';
  static const lessons = 'lessons';
  static const enrollments = 'enrollments';
  static const progress = 'progress';
  static const notes = 'notes';
  static const bookmarks = 'bookmarks';
  static const mutations = 'mutations';
  static const syncIssues = 'sync_issues';
  static const downloads = 'downloads';
  static const quizDrafts = 'quiz_drafts';
  static const meta = 'meta';

  static const all = {
    courses,
    lessons,
    enrollments,
    progress,
    notes,
    bookmarks,
    mutations,
    syncIssues,
    downloads,
    quizDrafts,
    meta,
  };
}

class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;
  final _changes = StreamController<Set<String>>.broadcast();

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final location =
        path ?? p.join(await dbFactory.getDatabasesPath(), 'steady_learn.db');
    final db = await dbFactory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: _create,
        singleInstance: location != inMemoryDatabasePath,
      ),
    );
    return AppDatabase._(db);
  }

  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?>? arguments,
  ]) => _db.rawQuery(sql, arguments);

  Future<T> write<T>(
    Set<String> tables,
    Future<T> Function(Transaction txn) action,
  ) async {
    final result = await _db.transaction(action);
    _changes.add(tables);
    return result;
  }

  Stream<T> watch<T>(Set<String> tables, Future<T> Function() read) {
    late final StreamController<T> controller;
    StreamSubscription<Set<String>>? subscription;
    var isReading = false;
    var isDirty = false;

    Future<void> emit() async {
      if (isReading) {
        isDirty = true;
        return;
      }
      isReading = true;
      do {
        isDirty = false;
        try {
          controller.add(await read());
        } catch (error, stackTrace) {
          controller.addError(error, stackTrace);
        }
      } while (isDirty);
      isReading = false;
    }

    controller = StreamController<T>(
      onListen: () {
        subscription = _changes.stream
            .where((changed) => changed.any(tables.contains))
            .listen((_) => emit());
        emit();
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  Future<String?> readMeta(String key) async {
    final rows = await query('SELECT value FROM meta WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> writeMeta(String key, String? value) =>
      write({Tables.meta}, (txn) => putMeta(txn, key, value));

  static Future<void> putMeta(
    DatabaseExecutor executor,
    String key,
    String? value,
  ) async {
    if (value == null) {
      await executor.delete(Tables.meta, where: 'key = ?', whereArgs: [key]);
      return;
    }
    await executor.insert(Tables.meta, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> clear() => write(Tables.all, (txn) async {
    for (final table in Tables.all) {
      await txn.delete(table);
    }
  });

  Future<void> close() async {
    await _changes.close();
    await _db.close();
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch()
      ..execute('''
            CREATE TABLE courses(
              id TEXT PRIMARY KEY, title TEXT NOT NULL, category TEXT NOT NULL,
              status TEXT NOT NULL, payload TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE lessons(
              id TEXT PRIMARY KEY, course_id TEXT NOT NULL,
              position INTEGER NOT NULL, payload TEXT NOT NULL)''')
      ..execute('CREATE INDEX lessons_course ON lessons(course_id)')
      ..execute('''
            CREATE TABLE enrollments(
              course_id TEXT PRIMARY KEY, id TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE progress(
              lesson_id TEXT PRIMARY KEY, id TEXT NOT NULL,
              position_seconds INTEGER NOT NULL, status TEXT NOT NULL,
              client_updated_at TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE notes(
              id TEXT PRIMARY KEY, lesson_id TEXT NOT NULL, body TEXT NOT NULL,
              at_seconds INTEGER, rev INTEGER, updated_at TEXT NOT NULL)''')
      ..execute('CREATE INDEX notes_lesson ON notes(lesson_id)')
      ..execute('''
            CREATE TABLE bookmarks(
              course_id TEXT PRIMARY KEY, id TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE mutations(
              seq INTEGER PRIMARY KEY AUTOINCREMENT,
              mutation_id TEXT NOT NULL UNIQUE, type TEXT NOT NULL,
              entity_key TEXT NOT NULL, data TEXT NOT NULL,
              base_rev INTEGER, attempts INTEGER NOT NULL DEFAULT 0)''')
      ..execute('CREATE INDEX mutations_entity ON mutations(entity_key)')
      ..execute('''
            CREATE TABLE sync_issues(
              id INTEGER PRIMARY KEY AUTOINCREMENT, message TEXT NOT NULL,
              detail TEXT, created_at TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE downloads(
              lesson_id TEXT PRIMARY KEY, file_name TEXT NOT NULL,
              size_bytes INTEGER NOT NULL, status TEXT NOT NULL)''')
      ..execute('''
            CREATE TABLE quiz_drafts(
              attempt_id TEXT PRIMARY KEY, answers TEXT NOT NULL)''')
      ..execute('CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT)');
    await batch.commit(noResult: true);
  }
}

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('appDatabaseProvider is not overridden'),
);
