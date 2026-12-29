import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<Directory> downloadDirectory() async {
  final root = await getApplicationSupportDirectory();
  return Directory(p.join(root.path, 'downloads')).create(recursive: true);
}

Future<void> deleteAllDownloadedFiles() async {
  final directory = await downloadDirectory();
  if (await directory.exists()) await directory.delete(recursive: true);
}
