import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/storage/download_directory.dart';
import '../../courses/domain/lesson.dart';

enum DownloadStatus { active, paused, completed }

class DownloadItem {
  const DownloadItem({
    required this.lesson,
    required this.fileName,
    required this.sizeBytes,
    required this.status,
  });

  final Lesson lesson;
  final String fileName;
  final int sizeBytes;
  final DownloadStatus status;
}

class DownloadRepository {
  DownloadRepository(this._db);

  final AppDatabase _db;

  Stream<List<DownloadItem>> watchAll() =>
      _db.watch({Tables.downloads, Tables.lessons}, readAll);

  Future<List<DownloadItem>> readAll() async {
    final rows = await _db.query('''
      SELECT d.*, l.payload FROM downloads d
      JOIN lessons l ON l.id = d.lesson_id
      ORDER BY l.course_id, l.position''');
    return [
      for (final row in rows)
        DownloadItem(
          lesson: Lesson.fromJson(
            jsonDecode(row['payload']! as String) as Map<String, dynamic>,
          ),
          fileName: row['file_name']! as String,
          sizeBytes: row['size_bytes']! as int,
          status: DownloadStatus.values.byName(row['status']! as String),
        ),
    ];
  }

  Future<void> save({
    required String lessonId,
    required String fileName,
    required int sizeBytes,
    required DownloadStatus status,
  }) => _db.write(
    {Tables.downloads},
    (txn) => txn.insert(Tables.downloads, {
      'lesson_id': lessonId,
      'file_name': fileName,
      'size_bytes': sizeBytes,
      'status': status.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );

  Future<void> setStatus(String lessonId, DownloadStatus status) => _db.write(
    {Tables.downloads},
    (txn) => txn.update(
      Tables.downloads,
      {'status': status.name},
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
    ),
  );

  Future<File?> completedFile(String lessonId) async {
    final rows = await _db.query(
      'SELECT file_name FROM downloads WHERE lesson_id = ? AND status = ?',
      [lessonId, DownloadStatus.completed.name],
    );
    if (rows.isEmpty) return null;
    final file = await fileFor(rows.first['file_name']! as String);
    if (await file.exists()) return file;
    await remove(lessonId);
    return null;
  }

  Future<File> fileFor(String fileName) async =>
      File(p.join((await downloadDirectory()).path, fileName));

  Future<File> partialFileFor(String fileName) => fileFor('$fileName.part');

  Future<void> remove(String lessonId) async {
    final rows = await _db.query(
      'SELECT file_name FROM downloads WHERE lesson_id = ?',
      [lessonId],
    );
    if (rows.isEmpty) return;
    final fileName = rows.first['file_name']! as String;
    for (final file in [
      await fileFor(fileName),
      await partialFileFor(fileName),
    ]) {
      if (await file.exists()) await file.delete();
    }
    await _db.write(
      {Tables.downloads},
      (txn) => txn.delete(
        Tables.downloads,
        where: 'lesson_id = ?',
        whereArgs: [lessonId],
      ),
    );
  }
}

final downloadRepositoryProvider = Provider<DownloadRepository>(
  (ref) => DownloadRepository(ref.watch(appDatabaseProvider)),
);

final downloadsProvider = StreamProvider.autoDispose<List<DownloadItem>>(
  (ref) => ref.watch(downloadRepositoryProvider).watchAll(),
);

final downloadStatusProvider = Provider.autoDispose
    .family<DownloadStatus?, String>((ref, lessonId) {
      final items = ref.watch(downloadsProvider).value ?? const [];
      for (final item in items) {
        if (item.lesson.id == lessonId) return item.status;
      }
      return null;
    });
