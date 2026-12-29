import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

class Playback {
  const Playback({
    required this.url,
    required this.mimeType,
    required this.sizeBytes,
    required this.resumeAtSeconds,
    this.hlsUrl,
  });

  factory Playback.fromJson(Json json) {
    final hls = json['hlsUrl'] as String?;
    return Playback(
      url: AppConfig.resolve(json['url'] as String),
      hlsUrl: hls == null ? null : AppConfig.resolve(hls),
      mimeType: json['mimeType'] as String,
      sizeBytes: json['sizeBytes'] as int,
      resumeAtSeconds: json['resumeAtSeconds'] as int,
    );
  }

  final Uri url;

  final Uri? hlsUrl;
  final String mimeType;
  final int sizeBytes;
  final int resumeAtSeconds;
}

class PlaybackRepository {
  PlaybackRepository(this._api);

  final ApiClient _api;

  Future<Playback> fetch(String lessonId) async =>
      Playback.fromJson(await _api.getObject(ApiEndpoints.playback(lessonId)));
}

final playbackRepositoryProvider = Provider<PlaybackRepository>(
  (ref) => PlaybackRepository(ref.watch(apiClientProvider)),
);
