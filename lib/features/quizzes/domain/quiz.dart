class Quiz {
  const Quiz({
    required this.id,
    required this.title,
    required this.questionCount,
    required this.passPercent,
    required this.attemptsUsed,
    required this.isPassed,
    this.timeLimitSeconds,
    this.maxAttempts,
    this.bestPercent,
  });

  factory Quiz.fromJson(Map<String, dynamic> json) => Quiz(
    id: json['id'] as String,
    title: json['title'] as String,
    questionCount: json['questionCount'] as int,
    passPercent: json['passPercent'] as int,
    attemptsUsed: json['attemptsUsed'] as int,
    isPassed: json['passed'] as bool,
    timeLimitSeconds: json['timeLimitSeconds'] as int?,
    maxAttempts: json['maxAttempts'] as int?,
    bestPercent: json['bestPercent'] as int?,
  );

  final String id;
  final String title;
  final int questionCount;
  final int passPercent;
  final int attemptsUsed;
  final bool isPassed;
  final int? timeLimitSeconds;
  final int? maxAttempts;
  final int? bestPercent;
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.text,
    required this.options,
    required this.isMultiple,
    this.correct,
    this.explanation,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
    id: json['id'] as String,
    text: json['text'] as String,
    options: (json['options'] as List).cast<String>(),
    isMultiple: json['isMultiple'] as bool,
    correct: (json['correct'] as List?)?.cast<int>().toSet(),
    explanation: json['explanation'] as String?,
  );

  final String id;
  final String text;
  final List<String> options;
  final bool isMultiple;

  final Set<int>? correct;
  final String? explanation;
}

typedef QuizAnswers = Map<String, Set<int>>;

class QuizAttempt {
  const QuizAttempt({
    required this.id,
    required this.isSubmitted,
    required this.serverTime,
    required this.questions,
    required this.answers,
    this.expiresAt,
    this.percent,
    this.isPassed,
  });

  factory QuizAttempt.fromJson(Map<String, dynamic> json) => QuizAttempt(
    id: json['id'] as String,
    isSubmitted: json['status'] == 'submitted',
    serverTime: DateTime.parse(json['serverTime'] as String),
    expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
    percent: json['percent'] as int?,
    isPassed: json['passed'] as bool?,
    questions: (json['questions'] as List)
        .cast<Map<String, dynamic>>()
        .map(QuizQuestion.fromJson)
        .toList(),
    answers: decodeAnswers(json['answers'] as List),
  );

  final String id;
  final bool isSubmitted;
  final DateTime serverTime;
  final DateTime? expiresAt;
  final int? percent;
  final bool? isPassed;
  final List<QuizQuestion> questions;
  final QuizAnswers answers;
}

QuizAnswers decodeAnswers(List<dynamic> json) => {
  for (final item in json.cast<Map<String, dynamic>>())
    item['questionId'] as String: (item['selected'] as List)
        .cast<int>()
        .toSet(),
};

List<Map<String, dynamic>> encodeAnswers(QuizAnswers answers) => [
  for (final MapEntry(key: id, value: selected) in answers.entries)
    {'questionId': id, 'selected': selected.toList()..sort()},
];
