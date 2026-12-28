import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../courses/data/course_repository.dart';
import '../../courses/domain/lesson.dart';
import '../../downloads/data/download_repository.dart';
import '../../downloads/presentation/download_button.dart';
import '../../notes/presentation/lesson_notes.dart';
import '../data/progress_repository.dart';
import 'media_lesson_player.dart';

class LessonScreen extends ConsumerWidget {
  const LessonScreen({required this.lessonId, super.key});

  final String lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(lessonProvider(lessonId))
      .when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (error, _) =>
            Scaffold(appBar: AppBar(), body: MessageView.error(error)),
        data: (lesson) => lesson == null
            ? Scaffold(
                appBar: AppBar(),
                body: const MessageView(
                  icon: Icons.search_off_rounded,
                  title: 'This lesson is no longer available',
                ),
              )
            : _LessonView(key: ValueKey(lesson.id), lesson: lesson),
      );
}

class _LessonView extends ConsumerStatefulWidget {
  const _LessonView({required this.lesson, super.key});

  final Lesson lesson;

  @override
  ConsumerState<_LessonView> createState() => _LessonViewState();
}

class _LessonViewState extends ConsumerState<_LessonView> {
  final _playerKey = GlobalKey<MediaLessonPlayerState>();

  Lesson get lesson => widget.lesson;

  @override
  void initState() {
    super.initState();
    if (lesson.type == LessonType.article && lesson.content == null) {
      Future.microtask(_loadContent);
    }
  }

  Future<void> _loadContent() async {
    try {
      await ref.read(courseRepositoryProvider).refreshLessons(lesson.courseId);
    } on ApiException catch (error) {
      if (mounted) showMessage(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(courseProvider(lesson.courseId)).value;
    final progress =
        ref.watch(courseProgressProvider(lesson.courseId)).value ?? const {};
    final lessons = ref.watch(lessonsProvider(lesson.courseId)).value ?? [];
    final isEnrolled = overview?.isEnrolled ?? false;
    final isCompleted = progress[lesson.id]?.isCompleted ?? false;
    final index = lessons.indexWhere((item) => item.id == lesson.id);
    final next = index >= 0 && index + 1 < lessons.length
        ? lessons[index + 1]
        : null;
    final canOpenNext = next != null && (isEnrolled || next.isPreview);

    return Scaffold(
      appBar: AppBar(
        title: Text(overview?.course.title ?? ''),
        actions: [
          if (lesson.type.hasFile && isEnrolled)
            DownloadButton(lessonId: lesson.id),
        ],
      ),
      body: SafeArea(
        child: ListView(
          children: [
            if (lesson.type.isPlayable && overview != null)
              MediaLessonPlayer(
                key: _playerKey,
                lesson: lesson,
                isTracked: isEnrolled,
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    lesson.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  if (lesson.type == LessonType.article)
                    _ArticleBody(content: lesson.content)
                  else if (lesson.content != null)
                    MarkdownBody(data: lesson.content!, selectable: true),
                  if (lesson.type == LessonType.pdf)
                    _PdfActions(lessonId: lesson.id),
                  if (isEnrolled) ...[
                    const SizedBox(height: 16),
                    _CompletionButton(
                      isCompleted: isCompleted,
                      onComplete: () => ref
                          .read(progressRepositoryProvider)
                          .save(
                            lessonId: lesson.id,
                            positionSeconds:
                                _playerKey.currentState?.positionSeconds ?? 0,
                            isCompleted: true,
                          ),
                    ),
                  ],
                  if (canOpenNext) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      icon: const Icon(Icons.skip_next_rounded),
                      label: Text('Next: ${next.title}'),
                      onPressed: () =>
                          context.pushReplacement('/lessons/${next.id}'),
                    ),
                  ],
                  if (isEnrolled) ...[
                    const Divider(height: 40),
                    LessonNotes(
                      lessonId: lesson.id,
                      currentPosition: lesson.type.isPlayable
                          ? () => _playerKey.currentState?.positionSeconds
                          : null,
                      onSeek: lesson.type.isPlayable
                          ? (seconds) =>
                                _playerKey.currentState?.seekTo(seconds)
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleBody extends StatelessWidget {
  const _ArticleBody({required this.content});

  final String? content;

  @override
  Widget build(BuildContext context) {
    final text = content;
    if (text == null) {
      return const Text(
        'This lesson has not been saved on your phone yet. '
        'Connect to the internet once to load it.',
      );
    }
    return MarkdownBody(data: text, selectable: true);
  }
}

class _PdfActions extends ConsumerWidget {
  const _PdfActions({required this.lessonId});

  final String lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(downloadStatusProvider(lessonId));
    if (status != DownloadStatus.completed) {
      return Row(
        children: [
          const Expanded(
            child: Text('Download this PDF once, then read it any time.'),
          ),
          DownloadButton(lessonId: lessonId),
        ],
      );
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: const Text('Open PDF'),
      onPressed: () async {
        final file = await ref
            .read(downloadRepositoryProvider)
            .completedFile(lessonId);
        if (file == null) return;
        final result = await OpenFilex.open(file.path);
        if (result.type != ResultType.done && context.mounted) {
          showMessage(context, 'Install a PDF reader to open this file.');
        }
      },
    );
  }
}

class _CompletionButton extends StatelessWidget {
  const _CompletionButton({
    required this.isCompleted,
    required this.onComplete,
  });

  final bool isCompleted;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) => isCompleted
      ? const Row(
          children: [
            Icon(Icons.check_circle_rounded),
            SizedBox(width: 8),
            Text('Lesson completed'),
          ],
        )
      : OutlinedButton.icon(
          icon: const Icon(Icons.check_rounded),
          label: const Text('Mark as completed'),
          onPressed: onComplete,
        );
}
