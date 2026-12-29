import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/connectivity.dart';
import '../data/quiz_repository.dart';
import '../domain/quiz.dart';

enum AnswerSaving { saved, saving, onPhoneOnly }

class QuizState {
  const QuizState({
    this.attempt,
    this.answers = const {},
    this.remaining,
    this.saving = AnswerSaving.saved,
    this.isSubmitting = false,
    this.error,
  });

  final QuizAttempt? attempt;
  final QuizAnswers answers;

  final Duration? remaining;
  final AnswerSaving saving;
  final bool isSubmitting;
  final Object? error;

  bool get isTimeUp => remaining == Duration.zero;

  QuizState copyWith({
    QuizAttempt? attempt,
    QuizAnswers? answers,
    Duration? remaining,
    AnswerSaving? saving,
    bool? isSubmitting,
    Object? error,
    bool clearError = false,
  }) => QuizState(
    attempt: attempt ?? this.attempt,
    answers: answers ?? this.answers,
    remaining: remaining ?? this.remaining,
    saving: saving ?? this.saving,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    error: clearError ? null : error ?? this.error,
  );
}

class QuizController extends Notifier<QuizState> {
  QuizController(this.quizId);

  static const _saveDelay = Duration(milliseconds: 700);
  static const _retryDelay = Duration(seconds: 5);

  final String quizId;

  Timer? _clock;
  Timer? _saveTimer;

  Duration _clockOffset = Duration.zero;

  QuizRepository get _repository => ref.read(quizRepositoryProvider);

  @override
  QuizState build() {
    ref.listen(connectivityProvider, (previous, next) {
      if (next.value != true) return;
      if (state.attempt == null && state.error != null) load();
      if (state.saving == AnswerSaving.onPhoneOnly) _saveOnServer();
    });
    ref.onDispose(() {
      _clock?.cancel();
      _saveTimer?.cancel();
    });
    Future.microtask(load);
    return const QuizState();
  }

  Future<void> load() async {
    if (!ref.mounted) return;
    state = state.copyWith(clearError: true);
    try {
      final attempt = await _repository.start(quizId);
      final draft = await _repository.readDraft(attempt.id);
      if (!ref.mounted) return;
      if (attempt.isSubmitted) {
        await _showResult(attempt);
        return;
      }
      _clockOffset = attempt.serverTime.difference(DateTime.now());
      state = QuizState(
        attempt: attempt,
        answers: {...attempt.answers, ...draft},
      );
      if (draft.isNotEmpty) _scheduleSave(Duration.zero);
      _startClock();
    } on Object catch (error) {
      if (ref.mounted) state = state.copyWith(error: error);
    }
  }

  Future<void> select(QuizQuestion question, int option) async {
    final attempt = state.attempt;
    if (attempt == null || attempt.isSubmitted || state.isTimeUp) return;

    final current = state.answers[question.id] ?? const <int>{};
    final Set<int> selected;
    if (!question.isMultiple) {
      selected = {option};
    } else if (current.contains(option)) {
      selected = {...current}..remove(option);
    } else {
      selected = {...current, option};
    }

    state = state.copyWith(
      answers: {...state.answers, question.id: selected},
      saving: AnswerSaving.saving,
    );
    await _repository.writeDraft(attempt.id, state.answers);
    if (!ref.mounted) return;
    _scheduleSave(_saveDelay);
  }

  Future<void> submit() async {
    final attempt = state.attempt;
    if (attempt == null || attempt.isSubmitted || state.isSubmitting) return;
    _saveTimer?.cancel();
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final result = await _submitOrLoadResult(attempt.id);
      if (ref.mounted) await _showResult(result);
    } on Object catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isSubmitting: false,
        saving: AnswerSaving.onPhoneOnly,
        error: error,
      );
      if (!state.isTimeUp) _scheduleSave(_retryDelay);
    }
  }

  Future<QuizAttempt> _submitOrLoadResult(String attemptId) async {
    try {
      return await _repository.submit(attemptId, state.answers);
    } on ApiException catch (error) {
      if (error.code != ErrorCodes.attemptClosed) rethrow;
      return _repository.getAttempt(attemptId);
    }
  }

  void _scheduleSave(Duration delay) {
    _saveTimer?.cancel();
    _saveTimer = Timer(delay, _saveOnServer);
  }

  Future<void> _saveOnServer() async {
    final attempt = state.attempt;
    if (attempt == null || attempt.isSubmitted || state.isSubmitting) return;
    final sent = state.answers;
    try {
      await _repository.saveAnswers(attempt.id, sent);
      if (!ref.mounted || state.isSubmitting) return;
      if (identical(sent, state.answers)) {
        state = state.copyWith(saving: AnswerSaving.saved, clearError: true);
      }
    } on ApiException catch (error) {
      if (!ref.mounted) return;
      if (error.code == ErrorCodes.attemptClosed) {
        await submit();
        return;
      }
      state = state.copyWith(saving: AnswerSaving.onPhoneOnly);
      if (error.isRetryable) _scheduleSave(error.retryAfter ?? _retryDelay);
    }
  }

  void _startClock() {
    _clock?.cancel();
    if (state.attempt?.expiresAt == null) return;
    _tick();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final expiresAt = state.attempt?.expiresAt;
    if (expiresAt == null) return;
    final left = expiresAt.difference(DateTime.now().add(_clockOffset));
    if (left > Duration.zero) {
      state = state.copyWith(remaining: left);
      return;
    }
    _clock?.cancel();
    state = state.copyWith(remaining: Duration.zero);
    submit();
  }

  Future<void> _showResult(QuizAttempt result) async {
    _clock?.cancel();
    _saveTimer?.cancel();
    state = QuizState(attempt: result, answers: result.answers);
    await _repository.deleteDraft(result.id);
  }
}

final quizControllerProvider = NotifierProvider.autoDispose
    .family<QuizController, QuizState, String>(QuizController.new);
