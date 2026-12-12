import 'dart:io';

import 'media_file_service.dart';

class RecordingService {
  const RecordingService._();

  static Directory getRecordingsDirectory() =>
      MediaFileService.getUserSubdirectory('Videos');

  static String buildFilename(String cameraName, DateTime timestamp) =>
      MediaFileService.buildTimestampedFilename(
        cameraName: cameraName,
        timestamp: timestamp,
        extension: 'mkv',
      );

  static Future<File> prepareRecordingFile({
    required String cameraName,
    Directory? directory,
    DateTime? timestamp,
  }) async {
    final targetDir = await MediaFileService.ensureDirectory(
      directory ?? getRecordingsDirectory(),
    );
    final filename = buildFilename(cameraName, timestamp ?? DateTime.now());
    return File('${targetDir.path}${Platform.pathSeparator}$filename');
  }

  static Future<void> openRecordingsFolder({Directory? directory}) =>
      MediaFileService.openFolder(directory ?? getRecordingsDirectory());
}
