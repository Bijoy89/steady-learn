import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/connectivity.dart';
import '../../../core/widgets/state_views.dart';
import '../../courses/domain/lesson.dart';
import '../../downloads/data/download_repository.dart';
import '../data/playback_repository.dart';
import '../data/progress_repository.dart';
import '../domain/lesson_progress.dart';

class MediaLessonPlayer extends ConsumerStatefulWidget {
  const MediaLessonPlayer({
    required this.lesson,
    required this.isTracked,
    super.key,
  });

  final Lesson lesson;

  final bool isTracked;

  @override
  ConsumerState<MediaLessonPlayer> createState() => MediaLessonPlayerState();
}

class MediaLessonPlayerState extends ConsumerState<MediaLessonPlayer>
    with WidgetsBindingObserver {
  static const _saveInterval = Duration(seconds: 10);
  static const _openTimeout = Duration(seconds: 30);
  static const _maxAutoRetries = 3;
  static const _completedFraction = 0.95;
  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  late final ProgressRepository _progress;

  VideoPlayerController? _controller;
  Timer? _saveTimer;
  Object? _error;
  int _lastPosition = 0;
  int? _lastSavedPosition;
  int _retries = 0;
  double _speed = 1;
  bool _wasPlaying = false;
  bool _isOpening = false;
  bool _hasSavedCompletion = false;

  int get positionSeconds => _lastPosition;

  @override
  void initState() {
    super.initState();
    _progress = ref.read(progressRepositoryProvider);
    WidgetsBinding.instance.addObserver(this);
    _saveTimer = Timer.periodic(_saveInterval, (_) {
      if (_controller?.value.isPlaying ?? false) _save();
    });
    _openFirstTime();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _save();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _controller?.pause();
      _save();
    }
  }

  Future<void> seekTo(int seconds) async {
    _lastPosition = seconds;
    await _controller?.seekTo(Duration(seconds: seconds));
  }

  Future<void> _openFirstTime() async {
    final saved = await _progress.find(widget.lesson.id);
    if (!mounted) return;
    _hasSavedCompletion = saved?.isCompleted ?? false;
    await _open(startAt: saved?.positionSeconds, autoPlay: false);
  }

  Future<void> _open({required int? startAt, required bool autoPlay}) async {
    if (_isOpening) return;
    _isOpening = true;
    setState(() => _error = null);

    final previous = _controller;
    _controller = null;
    previous?.removeListener(_onTick);
    await previous?.dispose();

    VideoPlayerController? next;
    try {
      final file = await ref
          .read(downloadRepositoryProvider)
          .completedFile(widget.lesson.id);
      var resumeAt = startAt;
      if (file != null) {
        next = VideoPlayerController.file(file);
      } else {
        final playback = await ref
            .read(playbackRepositoryProvider)
            .fetch(widget.lesson.id);
        resumeAt ??= playback.resumeAtSeconds;
        final hls = playback.hlsUrl;
        next = VideoPlayerController.networkUrl(
          hls ?? playback.url,
          formatHint: hls == null ? null : VideoFormat.hls,
        );
      }
      await next.initialize().timeout(_openTimeout);

      final length = next.value.duration.inSeconds;
      final isAtEnd = length > 0 && (resumeAt ?? 0) >= length - 2;
      _lastPosition = isAtEnd ? 0 : (resumeAt ?? 0);
      if (_lastPosition > 0) {
        await next.seekTo(Duration(seconds: _lastPosition));
      }
      await next.setPlaybackSpeed(_speed);
      if (!mounted) {
        await next.dispose();
        return;
      }
      next.addListener(_onTick);
      setState(() => _controller = next);
      if (autoPlay) await next.play();
    } on Object catch (error) {
      await next?.dispose();
      if (!mounted) return;
      _isOpening = false;
      _handleFailure(error, startAt: startAt);
    } finally {
      _isOpening = false;
    }
  }

  void _handleFailure(Object error, {required int? startAt}) {
    final isPermanent = error is ApiException && !error.isRetryable;
    if (isPermanent || _retries >= _maxAutoRetries) {
      setState(() => _error = error);
      return;
    }
    _retries++;
    Timer(Duration(seconds: _retries * 2), () {
      if (mounted) _open(startAt: startAt, autoPlay: _wasPlaying);
    });
  }

  void _retry() {
    _retries = 0;
    _open(
      startAt: _lastPosition > 0 ? _lastPosition : null,
      autoPlay: _wasPlaying,
    );
  }

  void _onTick() {
    final value = _controller?.value;
    if (value == null || !mounted) return;

    if (value.hasError) {
      _controller?.removeListener(_onTick);
      _save();
      _handleFailure(
        const ApiException(
          code: ErrorCodes.network,
          message: 'Playback stopped. We will continue where you left off.',
        ),
        startAt: _lastPosition,
      );
      return;
    }

    _lastPosition = value.position.inSeconds;
    if (value.isPlaying && !value.isBuffering) _retries = 0;
    if (_wasPlaying && !value.isPlaying) _save();
    _wasPlaying = value.isPlaying;

    final length = value.duration.inSeconds;
    if (!_hasSavedCompletion &&
        length > 0 &&
        _lastPosition >= length * _completedFraction) {
      _hasSavedCompletion = true;
      _save(isCompleted: true);
    }
  }

  void _save({bool isCompleted = false}) {
    if (!widget.isTracked) return;
    if (!isCompleted &&
        (_lastPosition == 0 || _lastPosition == _lastSavedPosition)) {
      return;
    }
    _lastSavedPosition = _lastPosition;
    unawaited(
      _progress.save(
        lessonId: widget.lesson.id,
        positionSeconds: _lastPosition,
        isCompleted: isCompleted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectivityProvider, (previous, next) {
      if (next.value == true && _error != null) _retry();
    });

    final controller = _controller;
    final error = _error;
    if (error != null) {
      return SizedBox(
        height: 260,
        child: MessageView.error(error, onRetry: _retry),
      );
    }
    if (controller == null) {
      return const AspectRatio(aspectRatio: 16 / 9, child: LoadingView());
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.lesson.type == LessonType.video)
          _VideoSurface(controller: controller)
        else
          const Padding(
            padding: EdgeInsets.all(32),
            child: Icon(Icons.headphones_rounded, size: 72),
          ),
        _Controls(
          controller: controller,
          speed: _speed,
          speeds: _speeds,
          onSeek: seekTo,
          onSpeed: (speed) {
            setState(() => _speed = speed);
            controller.setPlaybackSpeed(speed);
          },
        ),
      ],
    );
  }
}

class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    child: AspectRatio(
      aspectRatio: controller.value.aspectRatio,
      child: Stack(
        alignment: Alignment.center,
        children: [
          VideoPlayer(controller),
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => value.isBuffering
                ? const CircularProgressIndicator()
                : const SizedBox.shrink(),
          ),
        ],
      ),
    ),
  );
}

class _Controls extends StatefulWidget {
  const _Controls({
    required this.controller,
    required this.speed,
    required this.speeds,
    required this.onSeek,
    required this.onSpeed,
  });

  final VideoPlayerController controller;
  final double speed;
  final List<double> speeds;
  final ValueChanged<int> onSeek;
  final ValueChanged<double> onSpeed;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  double? _dragged;

  VideoPlayerController get controller => widget.controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) {
      final length = value.duration.inSeconds;
      final position = value.position.inSeconds.clamp(0, length);
      final shown = _dragged ?? position.toDouble();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            Row(
              children: [
                Text(formatDuration(shown.round())),
                Expanded(
                  child: Slider(
                    value: shown,
                    max: length == 0 ? 1 : length.toDouble(),
                    semanticFormatterCallback: (seconds) =>
                        formatDuration(seconds.round()),
                    onChanged: (seconds) => setState(() => _dragged = seconds),
                    onChangeEnd: (seconds) {
                      setState(() => _dragged = null);
                      widget.onSeek(seconds.round());
                    },
                  ),
                ),
                Text(formatDuration(length)),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                PopupMenuButton<double>(
                  tooltip: 'Playback speed',
                  initialValue: widget.speed,
                  onSelected: widget.onSpeed,
                  itemBuilder: (_) => [
                    for (final option in widget.speeds)
                      PopupMenuItem(value: option, child: Text('$option×')),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('${widget.speed}×'),
                  ),
                ),
                IconButton(
                  tooltip: 'Back 10 seconds',
                  icon: const Icon(Icons.replay_10_rounded),
                  onPressed: () =>
                      widget.onSeek((position - 10).clamp(0, length)),
                ),
                IconButton.filled(
                  tooltip: value.isPlaying ? 'Pause' : 'Play',
                  iconSize: 36,
                  icon: Icon(
                    value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  onPressed: value.isPlaying
                      ? controller.pause
                      : controller.play,
                ),
                IconButton(
                  tooltip: 'Forward 10 seconds',
                  icon: const Icon(Icons.forward_10_rounded),
                  onPressed: () =>
                      widget.onSeek((position + 10).clamp(0, length)),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
