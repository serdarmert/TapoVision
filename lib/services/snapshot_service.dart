import 'dart:io';
import 'dart:typed_data';

import 'media_file_service.dart';

class SnapshotService {
  const SnapshotService._();

  static Directory getSnapshotsDirectory() =>
      MediaFileService.getUserSubdirectory('Pictures');

  static String buildFilename(String cameraName, DateTime timestamp) =>
      MediaFileService.buildTimestampedFilename(
        cameraName: cameraName,
        timestamp: timestamp,
        extension: 'png',
      );

  static Future<File> saveSnapshot({
    required Uint8List pngBytes,
    required String cameraName,
    Directory? directory,
    DateTime? timestamp,
  }) async {
    final targetDir = await MediaFileService.ensureDirectory(
      directory ?? getSnapshotsDirectory(),
    );
    final filename = buildFilename(cameraName, timestamp ?? DateTime.now());
    final file = File('${targetDir.path}${Platform.pathSeparator}$filename');
    return file.writeAsBytes(pngBytes, flush: true);
  }

  static Future<void> openSnapshotsFolder({Directory? directory}) =>
      MediaFileService.openFolder(directory ?? getSnapshotsDirectory());
}
