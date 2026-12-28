import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/storage/app_database.dart';
import '../domain/quiz.dart';

class QuizRepository {
  QuizRepository(this._api, this._db);

  final ApiClient _api;
  final AppDatabase _db;

  Future<List<Quiz>> list(String courseId) async {
    final items = await _api.getList(ApiEndpoints.courseQuizzes(courseId));
    return items.map(Quiz.fromJson).toList();
  }

  Future<QuizAttempt> start(String quizId) async =>
      QuizAttempt.fromJson(await _api.post(ApiEndpoints.startAttempt(quizId)));

  Future<QuizAttempt> getAttempt(String id) async =>
      QuizAttempt.fromJson(await _api.getObject(ApiEndpoints.attempt(id)));

  Future<void> saveAnswers(String attemptId, QuizAnswers answers) => _api.put(
    ApiEndpoints.attemptAnswers(attemptId),
    data: {'answers': encodeAnswers(answers)},
  );

  Future<QuizAttempt> submit(String attemptId, QuizAnswers answers) async =>
      QuizAttempt.fromJson(
        await _api.post(
          ApiEndpoints.submitAttempt(attemptId),
          data: {'answers': encodeAnswers(answers)},
        ),
      );

  Future<QuizAnswers> readDraft(String attemptId) async {
    final rows = await _db.query(
      'SELECT answers FROM quiz_drafts WHERE attempt_id = ?',
      [attemptId],
    );
    if (rows.isEmpty) return {};
    return decodeAnswers(jsonDecode(rows.first['answers']! as String) as List);
  }

  Future<void> writeDraft(String attemptId, QuizAnswers answers) => _db.write(
    {Tables.quizDrafts},
    (txn) => txn.insert(Tables.quizDrafts, {
      'attempt_id': attemptId,
      'answers': jsonEncode(encodeAnswers(answers)),
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );

  Future<void> deleteDraft(String attemptId) => _db.write(
    {Tables.quizDrafts},
    (txn) => txn.delete(
      Tables.quizDrafts,
      where: 'attempt_id = ?',
      whereArgs: [attemptId],
    ),
  );
}

final quizRepositoryProvider = Provider<QuizRepository>(
  (ref) => QuizRepository(
    ref.watch(apiClientProvider),
    ref.watch(appDatabaseProvider),
  ),
);

final courseQuizzesProvider = FutureProvider.autoDispose
    .family<List<Quiz>, String>(
      (ref, courseId) => ref.watch(quizRepositoryProvider).list(courseId),
    );
