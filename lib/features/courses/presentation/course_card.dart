import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../domain/course.dart';

class CourseCard extends StatelessWidget {
  const CourseCard({required this.overview, this.onBookmark, super.key});

  final CourseOverview overview;
  final VoidCallback? onBookmark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final course = overview.course;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/courses/${course.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CourseThumbnail(url: course.thumbnailUrl, size: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.title,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      course.instructorName,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (overview.isEnrolled) ...[
                      LinearProgressIndicator(value: overview.progress),
                      const SizedBox(height: 4),
                      Text(
                        '${overview.completedLessons} of '
                        '${overview.totalLessons} lessons done',
                        style: theme.textTheme.bodySmall,
                      ),
                    ] else
                      Text(
                        '${course.priceLabel}  •  '
                        '${course.lessonCount} lessons',
                        style: theme.textTheme.labelLarge,
                      ),
                  ],
                ),
              ),
              if (onBookmark != null)
                IconButton(
                  tooltip: overview.isBookmarked
                      ? 'Remove from wishlist'
                      : 'Save to wishlist',
                  onPressed: onBookmark,
                  icon: Icon(
                    overview.isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CourseThumbnail extends StatelessWidget {
  const CourseThumbnail({required this.url, required this.size, super.key});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.school_outlined, color: scheme.outline),
    );
    final cacheSize = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : Image.network(
                AppConfig.resolve(url!).toString(),
                fit: BoxFit.cover,
                cacheWidth: cacheSize,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
