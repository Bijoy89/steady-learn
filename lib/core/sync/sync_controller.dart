import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_exception.dart';
import '../network/connectivity.dart';
import 'mutation_queue.dart';
import 'realtime_client.dart';
import 'sync_engine.dart';

class SyncState {
  const SyncState({this.isSyncing = false, this.error});

  final bool isSyncing;
  final ApiException? error;
}

class SyncController extends Notifier<SyncState> {
  static const _changeDelay = Duration(seconds: 2);
  static const _maxBackoff = Duration(minutes: 5);

  Timer? _timer;
  int _failures = 0;
  bool _isActive = false;

  @override
  SyncState build() {
    final added = ref
        .watch(mutationQueueProvider)
        .onAdded
        .listen((_) => _schedule(_changeDelay));
    final server = ref
        .watch(realtimeClientProvider)
        .onServerChange
        .listen((_) => _schedule(const Duration(milliseconds: 300)));
    ref.listen(connectivityProvider, (previous, next) {
      if (previous?.value == false && next.value == true) syncNow();
    });
    ref.onDispose(() {
      _timer?.cancel();
      added.cancel();
      server.cancel();
    });
    return const SyncState();
  }

  Future<void> start() async {
    _isActive = true;
    ref.read(realtimeClientProvider).start();
    await syncNow();
  }

  Future<void> pause() => ref.read(realtimeClientProvider).stop();

  Future<void> stop() async {
    _isActive = false;
    _timer?.cancel();
    await pause();
    await ref.read(syncEngineProvider).waitUntilIdle();
    state = const SyncState();
  }

  Future<void> syncNow() async {
    if (!_isActive) return;
    _timer?.cancel();
    state = const SyncState(isSyncing: true);
    ApiException? failure;
    try {
      await ref.read(syncEngineProvider).run();
      _failures = 0;
    } on ApiException catch (error) {
      failure = error;
    } on Object {
      failure = const ApiException(
        code: ErrorCodes.unknown,
        message: 'Sync failed. Your changes are safe on this phone.',
      );
    }
    if (!ref.mounted || !_isActive) return;
    state = SyncState(error: failure);
    if (failure != null && failure.isRetryable) {
      _schedule(failure.retryAfter ?? _nextBackoff());
    }
  }

  Duration _nextBackoff() {
    final seconds = 5 * (1 << min(_failures++, 6));
    return Duration(seconds: min(seconds, _maxBackoff.inSeconds));
  }

  void _schedule(Duration delay) {
    if (!_isActive || (_timer?.isActive ?? false)) return;
    _timer = Timer(delay, syncNow);
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
