import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/sync/sync_controller.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/downloads/presentation/download_controller.dart';
import 'router.dart';
import 'theme.dart';

class SteadyLearnApp extends ConsumerStatefulWidget {
  const SteadyLearnApp({super.key});

  @override
  ConsumerState<SteadyLearnApp> createState() => _SteadyLearnAppState();
}

class _SteadyLearnAppState extends ConsumerState<SteadyLearnApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume, onPause: _onPause);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _onResume() {
    if (ref.read(authControllerProvider) is! SignedIn) return;
    ref.read(syncControllerProvider.notifier).start();
    ref.read(downloadControllerProvider.notifier).resumeInterrupted();
  }

  void _onPause() => ref.read(syncControllerProvider.notifier).pause();

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(syncControllerProvider, (_, _) {})
      ..listen(downloadControllerProvider, (_, _) {});

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
