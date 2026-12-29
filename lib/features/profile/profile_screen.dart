import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_database.dart';
import '../../core/sync/mutation_queue.dart';
import '../../core/sync/sync_controller.dart';
import '../auth/presentation/auth_controller.dart';
import '../downloads/presentation/download_controller.dart';

typedef SyncIssue = ({int id, String message, String? detail});

final syncIssuesProvider = StreamProvider.autoDispose<List<SyncIssue>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watch({Tables.syncIssues}, () async {
    final rows = await db.query('SELECT * FROM sync_issues ORDER BY id DESC');
    return [
      for (final row in rows)
        (
          id: row['id']! as int,
          message: row['message']! as String,
          detail: row['detail'] as String?,
        ),
    ];
  });
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final sync = ref.watch(syncControllerProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final issues = ref.watch(syncIssuesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        children: [
          if (auth is SignedIn)
            ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(auth.user.name),
              subtitle: Text(auth.user.email),
            ),
          const Divider(),
          ListTile(
            leading: Icon(
              pending == 0
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_upload_outlined,
            ),
            title: Text(
              pending == 0
                  ? 'All your work is saved online'
                  : 'Changes waiting to be sent: $pending',
            ),
            subtitle: sync.error == null ? null : Text(sync.error!.message),
            trailing: sync.isSyncing
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(
                    onPressed: ref
                        .read(syncControllerProvider.notifier)
                        .syncNow,
                    child: const Text('Sync now'),
                  ),
          ),
          for (final issue in issues)
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded),
              title: Text(issue.message),
              subtitle: issue.detail == null
                  ? null
                  : SelectableText(issue.detail!),
              trailing: IconButton(
                tooltip: 'Dismiss',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _dismiss(ref, issue.id),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Sign out'),
            onTap: () => _signOut(context, ref, pending),
          ),
        ],
      ),
    );
  }

  Future<void> _dismiss(WidgetRef ref, int id) =>
      ref.read(appDatabaseProvider).write(
        {Tables.syncIssues},
        (txn) =>
            txn.delete(Tables.syncIssues, where: 'id = ?', whereArgs: [id]),
      );

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref,
    int pending,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          pending == 0
              ? 'Downloaded lessons will be removed from this phone.'
              : 'Changes not sent yet: $pending. They will be lost, and '
                    'downloaded lessons will be removed. Connect to the '
                    'internet and sync first to keep them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    ref.read(downloadControllerProvider.notifier).stopAll();
    await ref.read(authControllerProvider.notifier).logout();
  }
}
