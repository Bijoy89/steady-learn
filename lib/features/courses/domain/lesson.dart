enum LessonType {
  video,
  audio,
  article,
  pdf;

  static LessonType parse(String value) => LessonType.values.firstWhere(
    (type) => type.name == value,
    orElse: () => LessonType.article,
  );

  bool get isPlayable => this == video || this == audio;
  bool get hasFile => this != article;
}

class Lesson {
  const Lesson({
    required this.id,
    required this.courseId,
    required this.title,
    required this.type,
    required this.position,
    required this.isPreview,
    required this.isLocked,
    this.content,
    this.durationSeconds,
  });

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
    id: json['id'] as String,
    courseId: json['courseId'] as String,
    title: json['title'] as String,
    type: LessonType.parse(json['type'] as String),
    position: json['position'] as int,
    isPreview: json['isPreview'] as bool,
    isLocked: json['isLocked'] as bool,
    content: json['content'] as String?,
    durationSeconds: json['durationSeconds'] as int?,
  );

  final String id;
  final String courseId;
  final String title;
  final LessonType type;
  final int position;
  final bool isPreview;
  final bool isLocked;
  final String? content;
  final int? durationSeconds;
}
