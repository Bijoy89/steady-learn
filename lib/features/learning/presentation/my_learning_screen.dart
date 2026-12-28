import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/sync/sync_controller.dart';
import '../../../core/widgets/state_views.dart';
import '../../courses/data/course_repository.dart';
import '../../courses/presentation/course_card.dart';
import '../data/progress_repository.dart';
import '../domain/lesson_progress.dart';

class MyLearningScreen extends ConsumerWidget {
  const MyLearningScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resume = ref.watch(resumeTargetProvider).value;
    final isSyncing = ref.watch(
      syncControllerProvider.select((state) => state.isSyncing),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('My learning')),
      body: ref
          .watch(enrolledCoursesProvider)
          .when(
            loading: () => const LoadingView(),
            error: (error, _) => MessageView.error(error),
            data: (courses) {
              if (courses.isEmpty) {
                if (isSyncing) return const LoadingView();
                return MessageView(
                  icon: Icons.menu_book_outlined,
                  title: 'No courses yet',
                  message: 'Courses you join will appear here, even offline.',
                  actionLabel: 'Explore courses',
                  onAction: () => context.go('/explore'),
                );
              }
              return RefreshIndicator(
                onRefresh: ref.read(syncControllerProvider.notifier).syncNow,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (resume != null) _ResumeCard(target: resume),
                    for (final overview in courses)
                      CourseCard(
                        key: ValueKey(overview.course.id),
                        overview: overview,
                      ),
                  ],
                ),
              );
            },
          ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.target});

  final ResumeTarget target;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final position = target.positionSeconds > 0
        ? ' from ${formatDuration(target.positionSeconds)}'
        : '';
    return Card(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        textColor: scheme.onPrimaryContainer,
        iconColor: scheme.onPrimaryContainer,
        leading: const Icon(Icons.play_circle_fill_rounded, size: 40),
        title: Text('Continue$position'),
        subtitle: Text('${target.lessonTitle}\n${target.courseTitle}'),
        isThreeLine: true,
        onTap: () => context.push('/lessons/${target.lessonId}'),
      ),
    );
  }
}
