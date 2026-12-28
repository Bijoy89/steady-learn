class LessonProgress {
  const LessonProgress({
    required this.lessonId,
    required this.positionSeconds,
    required this.isCompleted,
  });

  factory LessonProgress.fromRow(Map<String, Object?> row) => LessonProgress(
    lessonId: row['lesson_id']! as String,
    positionSeconds: row['position_seconds']! as int,
    isCompleted: row['status'] == 'completed',
  );

  final String lessonId;
  final int positionSeconds;
  final bool isCompleted;
}

class ResumeTarget {
  const ResumeTarget({
    required this.lessonId,
    required this.lessonTitle,
    required this.courseTitle,
    required this.positionSeconds,
  });

  final String lessonId;
  final String lessonTitle;
  final String courseTitle;
  final int positionSeconds;
}

String formatDuration(int totalSeconds) {
  final hours = totalSeconds ~/ 3600;
  final minutes = totalSeconds ~/ 60 % 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}
