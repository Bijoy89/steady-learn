import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/connectivity.dart';
import '../../learning/data/playback_repository.dart';
import '../data/download_repository.dart';
import '../data/file_downloader.dart';

class DownloadController extends Notifier<Map<String, double>> {
  static const _maxAttempts = 4;

  final _queue = <String>[];
  String? _currentId;
  CancelToken? _cancelToken;

  @override
  Map<String, double> build() {
    ref.listen(connectivityProvider, (previous, next) {
      if (next.value == true) resumeInterrupted();
    });
    ref.onDispose(() => _cancelToken?.cancel());
    return const {};
  }

  Future<void> start(String lessonId) async {
    final playback = await ref.read(playbackRepositoryProvider).fetch(lessonId);
    await ref
        .read(downloadRepositoryProvider)
        .save(
          lessonId: lessonId,
          fileName: '$lessonId.${_extension(playback.mimeType)}',
          sizeBytes: playback.sizeBytes,
          status: DownloadStatus.active,
        );
    _enqueue(lessonId);
  }

  Future<void> resume(String lessonId) async {
    await ref
        .read(downloadRepositoryProvider)
        .setStatus(lessonId, DownloadStatus.active);
    _enqueue(lessonId);
  }

  Future<void> pause(String lessonId) async {
    await ref
        .read(downloadRepositoryProvider)
        .setStatus(lessonId, DownloadStatus.paused);
    _stop(lessonId);
  }

  Future<void> remove(String lessonId) async {
    _stop(lessonId);
    await ref.read(downloadRepositoryProvider).remove(lessonId);
  }

  Future<void> resumeInterrupted() async {
    final items = await ref.read(downloadRepositoryProvider).readAll();
    if (!ref.mounted) return;
    for (final item in items) {
      if (item.status == DownloadStatus.active) _enqueue(item.lesson.id);
    }
  }

  void stopAll() {
    _queue.clear();
    _cancelToken?.cancel();
  }

  void _enqueue(String lessonId) {
    final isRunning =
        _currentId == lessonId && !(_cancelToken?.isCancelled ?? false);
    if (isRunning || _queue.contains(lessonId)) return;
    _queue.add(lessonId);
    if (_currentId == null) unawaited(_runQueue());
  }

  void _stop(String lessonId) {
    _queue.remove(lessonId);
    if (_currentId == lessonId) _cancelToken?.cancel();
  }

  Future<void> _runQueue() async {
    while (_queue.isNotEmpty) {
      final lessonId = _queue.removeAt(0);
      _currentId = lessonId;
      _cancelToken = CancelToken();
      try {
        await _download(lessonId, _cancelToken!);
      } on Object {}
      _currentId = null;
      if (!ref.mounted) return;
      state = {...state}..remove(lessonId);
    }
  }

  Future<void> _download(String lessonId, CancelToken cancelToken) async {
    final repository = ref.read(downloadRepositoryProvider);
    for (var attempt = 1; !cancelToken.isCancelled; attempt++) {
      try {
        final playback = await ref
            .read(playbackRepositoryProvider)
            .fetch(lessonId);
        final fileName = '$lessonId.${_extension(playback.mimeType)}';
        final partial = await repository.partialFileFor(fileName);
        await ref
            .read(fileDownloaderProvider)
            .download(
              url: playback.url,
              partial: partial,
              sizeBytes: playback.sizeBytes,
              cancelToken: cancelToken,
              onProgress: (fraction) {
                if (ref.mounted && !cancelToken.isCancelled) {
                  state = {...state, lessonId: fraction};
                }
              },
            );
        if (cancelToken.isCancelled) return;
        await partial.rename((await repository.fileFor(fileName)).path);
        await repository.save(
          lessonId: lessonId,
          fileName: fileName,
          sizeBytes: playback.sizeBytes,
          status: DownloadStatus.completed,
        );
        return;
      } on Exception catch (error) {
        final isPermanent = error is ApiException && !error.isRetryable;
        if (cancelToken.isCancelled) return;
        if (isPermanent) {
          await repository.setStatus(lessonId, DownloadStatus.paused);
          return;
        }
        if (attempt >= _maxAttempts) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
        if (!ref.mounted) return;
      }
    }
  }

  static String _extension(String mimeType) =>
      switch (mimeType.split(';').first) {
        'video/mp4' => 'mp4',
        'video/webm' => 'webm',
        'video/quicktime' => 'mov',
        'audio/mpeg' => 'mp3',
        'audio/mp4' || 'audio/x-m4a' => 'm4a',
        'audio/wav' || 'audio/x-wav' => 'wav',
        'audio/ogg' => 'ogg',
        'application/pdf' => 'pdf',
        _ => 'bin',
      };
}

final downloadControllerProvider =
    NotifierProvider<DownloadController, Map<String, double>>(
      DownloadController.new,
    );
