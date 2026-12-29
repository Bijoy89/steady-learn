import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../data/quiz_repository.dart';
import '../domain/quiz.dart';

class QuizSection extends ConsumerWidget {
  const QuizSection({required this.courseId, super.key});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quizzes = ref.watch(courseQuizzesProvider(courseId));
    return quizzes.when(
      loading: () => const LinearProgressIndicator(),
      error: (error, _) => ListTile(
        leading: const Icon(Icons.quiz_outlined),
        title: const Text('Quizzes could not be loaded'),
        subtitle: Text(friendlyMessage(error)),
        trailing: IconButton(
          tooltip: 'Try again',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => ref.invalidate(courseQuizzesProvider(courseId)),
        ),
      ),
      data: (items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: Text(
                'Quizzes',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          for (final quiz in items)
            ListTile(
              leading: Icon(
                quiz.isPassed
                    ? Icons.check_circle_rounded
                    : Icons.quiz_outlined,
              ),
              title: Text(quiz.title),
              subtitle: Text(_describe(quiz)),
              onTap: () async {
                await context.push('/quizzes/${quiz.id}');
                if (!context.mounted) return;
                ref.invalidate(courseQuizzesProvider(courseId));
              },
            ),
        ],
      ),
    );
  }

  static String _describe(Quiz quiz) {
    final limit = quiz.timeLimitSeconds;
    final attempts = quiz.maxAttempts;
    return [
      '${quiz.questionCount} questions',
      if (limit != null) '${(limit / 60).ceil()} min',
      if (attempts != null) '${quiz.attemptsUsed}/$attempts attempts',
      if (quiz.bestPercent != null) 'best ${quiz.bestPercent}%',
    ].join('  •  ');
  }
}
