import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/connectivity.dart';
import '../sync/mutation_queue.dart';
import '../sync/sync_controller.dart';

class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(connectivityProvider).value ?? true;
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final hasError = ref.watch(
      syncControllerProvider.select((state) => state.error != null),
    );

    final waiting = pending == 1 ? '1 change' : '$pending changes';
    final (IconData, String)? content = switch ((isOnline, pending, hasError)) {
      (false, 0, _) => (
        Icons.cloud_off_rounded,
        'Offline. Saved lessons still work.',
      ),
      (false, _, _) => (
        Icons.cloud_off_rounded,
        'Offline. $waiting saved on this phone.',
      ),
      (true, > 0, true) => (
        Icons.cloud_upload_outlined,
        '$waiting saved on this phone. Retrying soon.',
      ),
      _ => null,
    };
    if (content == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(content.$1, size: 18, color: scheme.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  content.$2,
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
