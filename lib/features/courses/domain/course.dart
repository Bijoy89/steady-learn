class Course {
  const Course({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.level,
    required this.instructorName,
    required this.price,
    required this.lessonCount,
    required this.ratingCount,
    this.thumbnailUrl,
    this.ratingAverage,
  });

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String,
    category: json['category'] as String,
    level: json['level'] as String,
    instructorName: json['instructorName'] as String,
    price: json['price'] as int,
    lessonCount: json['lessonCount'] as int,
    ratingCount: json['ratingCount'] as int,
    thumbnailUrl: json['thumbnailUrl'] as String?,
    ratingAverage: (json['ratingAverage'] as num?)?.toDouble(),
  );

  final String id;
  final String title;
  final String description;
  final String category;
  final String level;
  final String instructorName;

  final int price;
  final int lessonCount;
  final int ratingCount;
  final String? thumbnailUrl;
  final double? ratingAverage;

  bool get isFree => price == 0;
  String get priceLabel => isFree ? 'Free' : '৳$price';
}

class CourseOverview {
  const CourseOverview({
    required this.course,
    required this.isEnrolled,
    required this.isBookmarked,
    required this.completedLessons,
    required this.knownLessons,
  });

  final Course course;
  final bool isEnrolled;
  final bool isBookmarked;
  final int completedLessons;

  final int knownLessons;

  int get totalLessons => knownLessons > 0 ? knownLessons : course.lessonCount;
  double get progress =>
      totalLessons == 0 ? 0 : (completedLessons / totalLessons).clamp(0.0, 1.0);
  bool get isCompleted => totalLessons > 0 && completedLessons >= totalLessons;
}
