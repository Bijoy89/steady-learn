import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../data/download_repository.dart';
import 'download_controller.dart';

class DownloadButton extends ConsumerStatefulWidget {
  const DownloadButton({required this.lessonId, super.key});

  final String lessonId;

  @override
  ConsumerState<DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends ConsumerState<DownloadButton> {
  bool _isStarting = false;

  Future<void> _start() async {
    setState(() => _isStarting = true);
    try {
      await ref
          .read(downloadControllerProvider.notifier)
          .start(widget.lessonId);
    } on ApiException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(downloadControllerProvider.notifier);
    final status = ref.watch(downloadStatusProvider(widget.lessonId));
    final fraction = ref.watch(
      downloadControllerProvider.select((state) => state[widget.lessonId]),
    );

    return switch (status) {
      DownloadStatus.completed => const IconButton(
        tooltip: 'Saved on this phone',
        onPressed: null,
        icon: Icon(Icons.download_done_rounded),
      ),
      DownloadStatus.active => IconButton(
        tooltip: 'Pause download',
        onPressed: () => controller.pause(widget.lessonId),
        icon: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(value: fraction, strokeWidth: 3),
        ),
      ),
      DownloadStatus.paused => IconButton(
        tooltip: 'Continue download',
        onPressed: () => controller.resume(widget.lessonId),
        icon: const Icon(Icons.downloading_rounded),
      ),
      null => IconButton(
        tooltip: 'Download for offline use',
        onPressed: _isStarting ? null : _start,
        icon: const Icon(Icons.download_rounded),
      ),
    };
  }
}
