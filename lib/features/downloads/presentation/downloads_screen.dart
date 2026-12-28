import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/state_views.dart';
import '../data/download_repository.dart';
import 'download_button.dart';
import 'download_controller.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Downloads')),
    body: ref
        .watch(downloadsProvider)
        .when(
          loading: () => const LoadingView(),
          error: (error, _) => MessageView.error(error),
          data: (items) {
            if (items.isEmpty) {
              return const MessageView(
                icon: Icons.download_for_offline_outlined,
                title: 'Nothing downloaded yet',
                message:
                    'Download lessons on Wi-Fi and study anywhere without '
                    'internet.',
              );
            }
            final total = items.fold(0, (sum, item) => sum + item.sizeBytes);
            return ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('${items.length} lessons, ${_megabytes(total)}'),
                ),
                for (final item in items)
                  ListTile(
                    key: ValueKey(item.lesson.id),
                    title: Text(item.lesson.title),
                    subtitle: Text(
                      '${_label(item.status)}  •  ${_megabytes(item.sizeBytes)}',
                    ),
                    onTap: () => context.push('/lessons/${item.lesson.id}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.status != DownloadStatus.completed)
                          DownloadButton(lessonId: item.lesson.id),
                        IconButton(
                          tooltip: 'Delete download',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => ref
                              .read(downloadControllerProvider.notifier)
                              .remove(item.lesson.id),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
  );

  static String _megabytes(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  static String _label(DownloadStatus status) => switch (status) {
    DownloadStatus.active => 'Downloading',
    DownloadStatus.paused => 'Paused',
    DownloadStatus.completed => 'Ready offline',
  };
}
