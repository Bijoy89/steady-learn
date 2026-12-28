import 'package:flutter_test/flutter_test.dart';
import 'package:steady_learn/features/learning/domain/lesson_progress.dart';
import 'package:steady_learn/features/quizzes/domain/quiz.dart';

void main() {
  test('answers survive being written to a draft and read back', () {
    final answers = {
      'q1': {2},
      'q2': {3, 0},
      'q3': <int>{},
    };

    final encoded = encodeAnswers(answers);

    expect(encoded[1], {
      'questionId': 'q2',
      'selected': [0, 3],
    });
    expect(decodeAnswers(encoded), answers);
  });

  test('durations are readable', () {
    expect(formatDuration(0), '0:00');
    expect(formatDuration(75), '1:15');
    expect(formatDuration(3700), '1:01:40');
  });
}
