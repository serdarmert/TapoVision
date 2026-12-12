import 'dart:io';

class MediaFileService {
  const MediaFileService._();

  static Directory getUserSubdirectory(String parentFolder) {
    final home =
        Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        Directory.current.path;
    return Directory(
      '$home${Platform.pathSeparator}$parentFolder${Platform.pathSeparator}TapoVision',
    );
  }

  static String buildTimestampedFilename({
    required String cameraName,
    required DateTime timestamp,
    required String extension,
  }) {
    final safeName = cameraName
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final prefix = safeName.isEmpty ? 'camera' : safeName;
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${timestamp.year}${two(timestamp.month)}${two(timestamp.day)}_'
        '${two(timestamp.hour)}${two(timestamp.minute)}${two(timestamp.second)}';
    return '${prefix}_$stamp.$extension';
  }

  static Future<Directory> ensureDirectory(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<void> openFolder(Directory dir) async {
    await ensureDirectory(dir);
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [dir.path]);
    }
  }
}
