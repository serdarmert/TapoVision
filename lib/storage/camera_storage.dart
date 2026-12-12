import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/camera_model.dart';

class CameraStorage {
  static const String storageKey = 'camera_list';
  static const String lastSelectedKey = 'last_selected_camera_id';
  static FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  static Future<void> _operationQueue = Future<void>.value();

  @visibleForTesting
  static void setSecureStorageForTesting(FlutterSecureStorage? storage) {
    _secureStorage = storage ?? const FlutterSecureStorage();
  }

  /// Serializes storage operations so read-modify-write secure storage
  /// backends (such as Windows DPAPI JSON file storage) never race and
  /// clobber concurrent key writes.
  static Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operationQueue = _operationQueue.catchError((Object _) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static Future<String?> loadLastSelectedCameraId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(lastSelectedKey);
  }

  static Future<void> saveLastSelectedCameraId(String? cameraId) async {
    final prefs = await SharedPreferences.getInstance();
    if (cameraId == null || cameraId.isEmpty) {
      await prefs.remove(lastSelectedKey);
    } else {
      await prefs.setString(lastSelectedKey, cameraId);
    }
  }

  static List<Map<String, dynamic>> _decodeCameraEntries(String? jsonString) {
    if (jsonString == null || jsonString.isEmpty) return const [];
    final decoded = jsonDecode(jsonString);
    if (decoded is! List) return const [];
    return decoded.whereType<Map<String, dynamic>>().toList();
  }

  static Future<List<CameraModel>> loadCameras() {
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(storageKey);
      final decoded = _decodeCameraEntries(jsonString);
      if (decoded.isEmpty) return [];

      final cameras = <CameraModel>[];
      var hasAnyLegacyCredentials = false;

      for (final entry in decoded) {
        final id = entry['id'] as String? ?? '';
        final legacyUsername = entry['username'] as String? ?? '';
        final legacyPassword = entry['password'] as String? ?? '';
        final hasLegacyCredentials =
            legacyUsername.isNotEmpty || legacyPassword.isNotEmpty;

        String username;
        String password;
        if (hasLegacyCredentials) {
          hasAnyLegacyCredentials = true;
          // Move credentials written by earlier versions out of preferences.
          await _writeCredentials(id, legacyUsername, legacyPassword);
          username = legacyUsername;
          password = legacyPassword;
        } else {
          username =
              await _secureStorage.read(key: _usernameKey(id)) ?? '';
          password =
              await _secureStorage.read(key: _passwordKey(id)) ?? '';
        }

        final base = CameraModel.fromJson(entry);
        cameras.add(base.copyWith(username: username, password: password));
      }

      if (hasAnyLegacyCredentials) {
        await prefs.setString(
          storageKey,
          jsonEncode(cameras.map((camera) => camera.toJson()).toList()),
        );
      }

      return cameras;
    });
  }

  static Future<void> saveCameras(List<CameraModel> cameras) {
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();

      final previousJson = prefs.getString(storageKey);
      Set<String> previousIds;
      try {
        previousIds = _decodeCameraEntries(previousJson)
            .map((entry) => entry['id'] as String? ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
      } catch (_) {
        previousIds = <String>{};
      }

      for (final camera in cameras) {
        await _writeCredentials(camera.id, camera.username, camera.password);
      }

      final currentIds = cameras.map((camera) => camera.id).toSet();
      for (final removedId in previousIds.difference(currentIds)) {
        await _deleteCredentials(removedId);
      }

      final jsonString = jsonEncode(
        cameras.map((camera) => camera.toJson()).toList(),
      );

      await prefs.setString(storageKey, jsonString);
    });
  }

  static String _usernameKey(String id) => 'camera_${id}_username';
  static String _passwordKey(String id) => 'camera_${id}_password';

  static Future<void> _writeCredentials(
    String id,
    String username,
    String password,
  ) async {
    if (id.isEmpty) return;
    await _secureStorage.write(key: _usernameKey(id), value: username);
    await _secureStorage.write(key: _passwordKey(id), value: password);
  }

  static Future<void> _deleteCredentials(String id) async {
    if (id.isEmpty) return;
    await _secureStorage.delete(key: _usernameKey(id));
    await _secureStorage.delete(key: _passwordKey(id));
  }
}
