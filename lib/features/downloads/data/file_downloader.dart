import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FileDownloader {
  FileDownloader(this._dio);

  final Dio _dio;

  Future<void> download({
    required Uri url,
    required File partial,
    required int sizeBytes,
    required CancelToken cancelToken,
    required void Function(double fraction) onProgress,
  }) async {
    var received = await partial.exists() ? await partial.length() : 0;
    if (received > sizeBytes) {
      await partial.delete();
      received = 0;
    }
    if (received == sizeBytes && sizeBytes > 0) return;

    final response = await _dio.getUri<ResponseBody>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {if (received > 0) 'Range': 'bytes=$received-'},
      ),
    );

    final isResumed = response.statusCode == HttpStatus.partialContent;
    if (!isResumed) received = 0;

    final output = await partial.open(
      mode: isResumed ? FileMode.append : FileMode.write,
    );
    try {
      var lastPercent = -1;
      await for (final chunk in response.data!.stream) {
        await output.writeFrom(chunk);
        received += chunk.length;
        final percent = sizeBytes == 0 ? 0 : received * 100 ~/ sizeBytes;
        if (percent != lastPercent) {
          lastPercent = percent;
          onProgress((percent / 100).clamp(0.0, 1.0));
        }
      }
    } finally {
      await output.close();
    }

    if (received != sizeBytes) {
      throw HttpException('Got $received of $sizeBytes bytes', uri: url);
    }
  }
}

final fileDownloaderProvider = Provider<FileDownloader>(
  (ref) => FileDownloader(
    Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
    ),
  ),
);
