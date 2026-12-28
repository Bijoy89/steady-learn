import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/sync/sync_controller.dart';
import '../../../core/widgets/state_views.dart';
import '../../downloads/presentation/download_button.dart';
import '../../learning/data/progress_repository.dart';
import '../../learning/domain/lesson_progress.dart';
import '../../payments/data/payment_repository.dart';
import '../../payments/presentation/payment_screen.dart';
import '../../quizzes/presentation/quiz_section.dart';
import '../data/course_repository.dart';
import '../domain/course.dart';
import '../domain/lesson.dart';

class CourseDetailScreen extends ConsumerStatefulWidget {
  const CourseDetailScreen({required this.courseId, super.key});

  final String courseId;

  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
  bool _isBusy = false;
  bool _isRefreshing = true;
  Object? _refreshError;

  String get _courseId => widget.courseId;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await _refreshLessons();
      await _finishOpenPayment();
    });
  }

  Future<void> _refreshLessons() async {
    if (!mounted) return;
    setState(() {
      _isRefreshing = true;
      _refreshError = null;
    });
    Object? failure;
    try {
      await ref.read(courseRepositoryProvider).refreshLessons(_courseId);
    } on ApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      _refreshError = failure;
    });
  }

  Future<void> _finishOpenPayment() async {
    if (!mounted) return;
    try {
      final status = await ref
          .read(paymentRepositoryProvider)
          .settle(_courseId);
      if (status == PaymentStatus.paid) await _unlock();
    } on ApiException {}
  }

  Future<void> _unlock() async {
    if (!mounted) return;
    await ref.read(syncControllerProvider.notifier).syncNow();
    await _refreshLessons();
  }

  Future<void> _enroll(Course course) async {
    setState(() => _isBusy = true);
    try {
      if (course.isFree) {
        await ref.read(courseRepositoryProvider).enrollFree(course.id);
        await _unlock();
      } else {
        await _buy(course);
      }
    } on ApiException catch (error) {
      if (error.code == ErrorCodes.alreadyEnrolled) await _unlock();
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _buy(Course course) async {
    final payments = ref.read(paymentRepositoryProvider);
    final url = await payments.checkout(course.id);
    if (!mounted) return;
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => PaymentScreen(url: url)));
    final status = await payments.settle(course.id);
    if (status == PaymentStatus.paid) await _unlock();
    if (!mounted) return;
    showMessage(context, switch (status) {
      PaymentStatus.paid => 'Payment received. The course is yours.',
      PaymentStatus.pending =>
        'Payment not confirmed yet. We check again when you open this course.',
      _ => 'The payment was not completed.',
    });
  }

  @override
  Widget build(BuildContext context) => ref
      .watch(courseProvider(_courseId))
      .when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (error, _) =>
            Scaffold(appBar: AppBar(), body: MessageView.error(error)),
        data: (overview) => overview == null
            ? Scaffold(
                appBar: AppBar(),
                body: const MessageView(
                  icon: Icons.search_off_rounded,
                  title: 'This course is no longer available',
                ),
              )
            : _buildCourse(context, overview),
      );

  Widget _buildCourse(BuildContext context, CourseOverview overview) {
    final theme = Theme.of(context);
    final course = overview.course;
    final lessons = ref.watch(lessonsProvider(_courseId)).value ?? const [];
    final progress =
        ref.watch(courseProgressProvider(_courseId)).value ?? const {};

    return Scaffold(
      appBar: AppBar(title: Text(course.title)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _buildAction(overview, lessons, progress),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refreshLessons,
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(course.title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(_facts(course), style: theme.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Text(course.description),
                  if (overview.isEnrolled) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: overview.progress),
                    const SizedBox(height: 4),
                    Text(
                      overview.isCompleted
                          ? 'Course completed'
                          : '${overview.completedLessons} of '
                                '${overview.totalLessons} lessons done',
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text('Lessons', style: theme.textTheme.titleLarge),
                ],
              ),
            ),
            if (lessons.isEmpty) _buildEmptyLessons(),
            for (final lesson in lessons)
              _LessonTile(
                key: ValueKey(lesson.id),
                lesson: lesson,
                progress: progress[lesson.id],
                isEnrolled: overview.isEnrolled,
              ),
            if (overview.isEnrolled) QuizSection(courseId: _courseId),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyLessons() {
    final error = _refreshError;
    if (_isRefreshing) return const LinearProgressIndicator();
    if (error != null) {
      return MessageView.error(error, onRetry: _refreshLessons);
    }
    return const MessageView(
      icon: Icons.hourglass_empty_rounded,
      title: 'Lessons are coming soon',
    );
  }

  Widget _buildAction(
    CourseOverview overview,
    List<Lesson> lessons,
    Map<String, LessonProgress> progress,
  ) {
    final course = overview.course;
    if (!overview.isEnrolled) {
      return FilledButton(
        onPressed: _isBusy ? null : () => _enroll(course),
        child: Text(
          _isBusy
              ? 'Please wait…'
              : course.isFree
              ? 'Join for free'
              : 'Buy for ${course.priceLabel}',
        ),
      );
    }
    final next =
        lessons
            .where((lesson) => !(progress[lesson.id]?.isCompleted ?? false))
            .firstOrNull ??
        lessons.firstOrNull;
    return FilledButton.icon(
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(progress.isEmpty ? 'Start learning' : 'Continue learning'),
      onPressed: next == null
          ? null
          : () => context.push('/lessons/${next.id}'),
    );
  }

  static String _facts(Course course) {
    final rating = course.ratingAverage;
    return [
      course.instructorName,
      course.level,
      if (rating != null)
        '★ ${rating.toStringAsFixed(1)} (${course.ratingCount})',
    ].join('  •  ');
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({
    required this.lesson,
    required this.progress,
    required this.isEnrolled,
    super.key,
  });

  final Lesson lesson;
  final LessonProgress? progress;
  final bool isEnrolled;

  @override
  Widget build(BuildContext context) {
    final isOpen = isEnrolled || lesson.isPreview;
    final isCompleted = progress?.isCompleted ?? false;
    final duration = lesson.durationSeconds;
    return ListTile(
      enabled: isOpen,
      leading: Icon(
        isCompleted
            ? Icons.check_circle_rounded
            : isOpen
            ? _typeIcon
            : Icons.lock_outline_rounded,
      ),
      title: Text(lesson.title),
      subtitle: Text(
        [
          lesson.type.name,
          if (duration != null) formatDuration(duration),
          if (!isEnrolled && lesson.isPreview) 'free preview',
        ].join('  •  '),
      ),
      trailing: isEnrolled && lesson.type.hasFile
          ? DownloadButton(lessonId: lesson.id)
          : null,
      onTap: () => context.push('/lessons/${lesson.id}'),
    );
  }

  IconData get _typeIcon => switch (lesson.type) {
    LessonType.video => Icons.play_circle_outline_rounded,
    LessonType.audio => Icons.headphones_rounded,
    LessonType.article => Icons.article_outlined,
    LessonType.pdf => Icons.picture_as_pdf_outlined,
  };
}
