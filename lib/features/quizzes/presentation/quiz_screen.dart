import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../learning/domain/lesson_progress.dart';
import '../domain/quiz.dart';
import 'quiz_controller.dart';

class QuizScreen extends ConsumerWidget {
  const QuizScreen({required this.quizId, super.key});

  final String quizId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(quizControllerProvider(quizId));
    final controller = ref.read(quizControllerProvider(quizId).notifier);
    final attempt = state.attempt;

    if (attempt == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Quiz')),
        body: state.error == null
            ? const LoadingView()
            : MessageView.error(state.error!, onRetry: controller.load),
      );
    }

    final remaining = state.remaining;
    return Scaffold(
      appBar: AppBar(
        title: Text(attempt.isSubmitted ? 'Your result' : 'Quiz'),
        actions: [
          if (remaining != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                formatDuration(remaining.inSeconds),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (attempt.isSubmitted)
              _ResultCard(attempt: attempt)
            else
              _SavingStatus(state: state),
            for (final (index, question) in attempt.questions.indexed)
              _QuestionCard(
                key: ValueKey(question.id),
                number: index + 1,
                question: question,
                selected: state.answers[question.id] ?? const {},
                onSelect:
                    attempt.isSubmitted || state.isTimeUp || state.isSubmitting
                    ? null
                    : (option) => controller.select(question, option),
              ),
            const SizedBox(height: 16),
            if (!attempt.isSubmitted)
              FilledButton(
                onPressed: state.isSubmitting
                    ? null
                    : () => _confirmSubmit(context, state, controller),
                child: Text(
                  state.isSubmitting ? 'Submitting…' : 'Submit answers',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSubmit(
    BuildContext context,
    QuizState state,
    QuizController controller,
  ) async {
    final answered = state.answers.values
        .where((selected) => selected.isNotEmpty)
        .length;
    final missing = state.attempt!.questions.length - answered;
    if (missing > 0 && !state.isTimeUp) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Submit now?'),
          content: Text('Questions without an answer: $missing'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep working'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await controller.submit();
  }
}

class _SavingStatus extends StatelessWidget {
  const _SavingStatus({required this.state});

  final QuizState state;

  @override
  Widget build(BuildContext context) {
    final error = state.error;
    final (icon, text) = switch (state.saving) {
      _ when error != null => (
        Icons.cloud_off_rounded,
        state.isTimeUp
            ? 'Time is up. Reconnect and press submit to see your result.'
            : '${friendlyMessage(error)} Your answers are safe on this phone.',
      ),
      AnswerSaving.saved => (Icons.cloud_done_outlined, 'Answers saved'),
      AnswerSaving.saving => (Icons.cloud_upload_outlined, 'Saving…'),
      AnswerSaving.onPhoneOnly => (
        Icons.cloud_off_rounded,
        'Saved on this phone. Sending when you are back online.',
      ),
    };
    return Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.attempt});

  final QuizAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final isPassed = attempt.isPassed ?? false;
    return Card(
      child: ListTile(
        leading: Icon(
          isPassed ? Icons.emoji_events_outlined : Icons.refresh_rounded,
          size: 36,
        ),
        title: Text('${attempt.percent ?? 0}%'),
        subtitle: Text(
          isPassed
              ? 'You passed.'
              : 'Not passed yet. Review the answers below.',
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.number,
    required this.question,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final int number;
  final QuizQuestion question;
  final Set<int> selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final explanation = question.explanation ?? '';
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. ${question.text}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (question.isMultiple) const Text('Choose all that apply'),
            for (final (index, option) in question.options.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                selected: selected.contains(index),
                leading: Icon(_optionIcon(index)),
                title: Text(option),
                trailing: _verdict(index),
                onTap: onSelect == null ? null : () => onSelect!(index),
              ),
            if (explanation.isNotEmpty) Text(explanation),
          ],
        ),
      ),
    );
  }

  IconData _optionIcon(int index) {
    final isSelected = selected.contains(index);
    if (question.isMultiple) {
      return isSelected
          ? Icons.check_box_rounded
          : Icons.check_box_outline_blank_rounded;
    }
    return isSelected
        ? Icons.radio_button_checked_rounded
        : Icons.radio_button_off_rounded;
  }

  Widget? _verdict(int index) {
    final correct = question.correct;
    if (correct == null) return null;
    if (correct.contains(index)) {
      return const Icon(Icons.check_rounded, semanticLabel: 'Correct answer');
    }
    if (selected.contains(index)) {
      return const Icon(Icons.close_rounded, semanticLabel: 'Wrong answer');
    }
    return null;
  }
}
