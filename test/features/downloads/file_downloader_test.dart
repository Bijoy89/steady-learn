import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_learn/features/downloads/data/file_downloader.dart';

void main() {
  final content = List<int>.generate(1000, (index) => index % 256);
  late HttpServer server;
  late Directory folder;
  late File partial;
  final ranges = <String?>[];

  setUp(() async {
    ranges.clear();
    folder = await Directory.systemTemp.createTemp('downloader_test');
    partial = File('${folder.path}/lesson.mp4.part');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = request.headers.value('range');
      ranges.add(range);
      var start = 0;
      if (range != null) {
        start = int.parse(RegExp(r'\d+').firstMatch(range)!.group(0)!);
        request.response.statusCode = HttpStatus.partialContent;
      }
      request.response.add(content.sublist(start));
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  Future<void> download() => FileDownloader(Dio()).download(
    url: Uri.parse('http://127.0.0.1:${server.port}/file'),
    partial: partial,
    sizeBytes: content.length,
    cancelToken: CancelToken(),
    onProgress: (_) {},
  );

  test('downloads a complete file', () async {
    await download();

    expect(ranges, [null]);
    expect(await partial.readAsBytes(), content);
  });

  test('continues from the last saved byte', () async {
    await partial.writeAsBytes(content.sublist(0, 400));

    await download();

    expect(ranges, ['bytes=400-']);
    expect(await partial.readAsBytes(), content);
  });

  test('does not contact the server when nothing is missing', () async {
    await partial.writeAsBytes(content);

    await download();

    expect(ranges, isEmpty);
  });
}
