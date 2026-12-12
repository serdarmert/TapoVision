import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tapovision/controllers/camera_controller.dart';
import 'package:tapovision/models/camera_model.dart';
import 'package:tapovision/screens/splash_screen.dart';
import 'package:tapovision/services/recording_service.dart';
import 'package:tapovision/services/rtsp_service.dart';
import 'package:tapovision/services/snapshot_service.dart';
import 'package:tapovision/storage/camera_storage.dart';

void main() {
  group('CameraModel', () {
    test('escapes RTSP credentials in the stream URL', () {
      const camera = CameraModel(
        id: 'front-door',
        name: 'Front door',
        ipAddress: '192.168.1.20',
        username: 'camera user',
        password: 'p@ss:word',
      );

      expect(
        camera.rtspUrl,
        'rtsp://camera%20user:p%40ss%3Aword@192.168.1.20:554/stream1',
      );
      expect(camera.displayEndpoint, '192.168.1.20:554/stream1');
    });

    test('parses IPv4 host:port without wrapping in IPv6 brackets', () {
      const camera = CameraModel(
        id: 'garage',
        name: 'Garage',
        ipAddress: '192.168.1.30:8554',
        username: 'admin',
        password: 'secret',
      );

      expect(camera.rtspUrl, 'rtsp://admin:secret@192.168.1.30:8554/stream1');
      expect(camera.displayEndpoint, '192.168.1.30:8554/stream1');
    });

    test('wraps bare IPv6 address and preserves bracketed IPv6 with port', () {
      const bareV6 = CameraModel(
        id: 'v6-bare',
        name: 'V6 Bare',
        ipAddress: 'fe80::1',
        port: 554,
        streamPath: 'stream2',
        username: '',
        password: '',
      );
      expect(bareV6.rtspUrl, 'rtsp://[fe80::1]:554/stream2');

      const bracketedV6 = CameraModel(
        id: 'v6-port',
        name: 'V6 Port',
        ipAddress: '[::1]:8554',
        username: 'u',
        password: 'p',
      );
      expect(bracketedV6.rtspUrl, 'rtsp://u:p@[::1]:8554/stream1');
    });

    test('sanitizes accidental scheme and trailing path from host input', () {
      expect(
        CameraModel.sanitizeHostInput('  rtsp://192.168.1.20:554/stream1  '),
        '192.168.1.20:554',
      );
      expect(CameraModel.sanitizeHostInput('192.168.1.20/'), '192.168.1.20');
      expect(CameraModel.sanitizeHostInput('fe80::1'), 'fe80::1');
    });

    test('serializes and deserializes port and streamPath without secrets', () {
      const original = CameraModel(
        id: 'cam-1',
        name: 'Backyard',
        ipAddress: '10.0.0.5',
        port: 8554,
        streamPath: '/stream2',
        username: 'u',
        password: 'secret',
      );

      final json = original.toJson();
      expect(json.containsKey('username'), isFalse);
      expect(json.containsKey('password'), isFalse);
      expect(json['port'], 8554);
      expect(json['streamPath'], 'stream2');

      final restored = CameraModel.fromJson(json);
      expect(restored.id, original.id);
      expect(restored.port, 8554);
      expect(restored.streamPath, 'stream2');
    });
  });

  group('RtspService', () {
    test('redacts embedded credentials from error messages', () {
      expect(
        RtspService.sanitizeErrorMessage(
          'Failed to open rtsp://admin:super%40secret@192.168.1.20:554/stream1.',
        ),
        'Failed to open rtsp://***@192.168.1.20:554/stream1.',
      );
      expect(
        RtspService.sanitizeErrorMessage('Connection refused'),
        'Connection refused',
      );
    });
  });

  group('SnapshotService', () {
    test('builds sanitized timestamped PNG filenames', () {
      final ts = DateTime(2026, 3, 5, 9, 4, 7);
      expect(
        SnapshotService.buildFilename('Front Door / Porch!', ts),
        'Front_Door_Porch_20260305_090407.png',
      );
      expect(
        SnapshotService.buildFilename('   ', ts),
        'camera_20260305_090407.png',
      );
    });
  });

  group('RecordingService', () {
    test('builds sanitized timestamped MKV filenames', () {
      final ts = DateTime(2026, 12, 11, 18, 30, 5);
      expect(
        RecordingService.buildFilename('Backyard Cam #2', ts),
        'Backyard_Cam_2_20261211_183005.mkv',
      );
      expect(
        RecordingService.buildFilename('', ts),
        'camera_20261211_183005.mkv',
      );
    });
  });

  group('CameraController', () {
    const cam1 = CameraModel(
      id: '1',
      name: 'Living Room',
      ipAddress: '192.168.1.10',
      username: 'u',
      password: 'p',
    );
    const cam2 = CameraModel(
      id: '2',
      name: 'Driveway',
      ipAddress: '192.168.1.11',
      username: 'u',
      password: 'p',
    );
    const cam3 = CameraModel(
      id: '3',
      name: 'Garden',
      ipAddress: '192.168.1.12',
      username: 'u',
      password: 'p',
    );

    test(
      'restores last selected camera and cycles with next/previous',
      () async {
        String? savedSelection;
        final controller = CameraController(
          loadCameras: () async => [cam1, cam2],
          saveCameras: (_) async {},
          loadLastSelectedId: () async => '2',
          saveLastSelectedId: (id) async => savedSelection = id,
          stopStream: () async {},
        );

        await controller.loadCameras();

        expect(controller.loading, isFalse);
        expect(controller.loadError, isNull);
        expect(controller.cameras.length, 2);
        expect(controller.selectedCamera?.id, '2');

        controller.selectNext();
        expect(controller.selectedCamera?.id, '1');
        expect(savedSelection, '1');

        controller.selectPrevious();
        expect(controller.selectedCamera?.id, '2');
        expect(savedSelection, '2');

        controller.dispose();
      },
    );

    test('reorders cameras and reverts on persistence failure', () async {
      var persistedOrder = <String>[];
      var shouldFail = false;

      final controller = CameraController(
        loadCameras: () async => [cam1, cam2, cam3],
        saveCameras: (list) async {
          if (shouldFail) throw Exception('write error');
          persistedOrder = list.map((c) => c.id).toList();
        },
        loadLastSelectedId: () async => null,
        saveLastSelectedId: (_) async {},
        stopStream: () async {},
      );

      await controller.loadCameras();

      expect(await controller.reorderCameras(0, 2), isNull);
      expect(controller.cameras.map((c) => c.id).toList(), ['2', '3', '1']);
      expect(persistedOrder, ['2', '3', '1']);

      shouldFail = true;
      final error = await controller.reorderCameras(2, 0);
      expect(error, isNotNull);
      expect(controller.cameras.map((c) => c.id).toList(), ['2', '3', '1']);

      controller.dispose();
    });

    test(
      'adds, updates, and deletes cameras and stops stream when empty',
      () async {
        var persisted = <CameraModel>[];
        var stopCalls = 0;

        final controller = CameraController(
          loadCameras: () async => [],
          saveCameras: (list) async => persisted = List.of(list),
          loadLastSelectedId: () async => null,
          saveLastSelectedId: (_) async {},
          stopStream: () async => stopCalls++,
        );

        await controller.loadCameras();
        expect(controller.selectedCamera, isNull);

        expect(await controller.addCamera(cam1), isNull);
        expect(controller.selectedCamera?.id, '1');
        expect(persisted.length, 1);

        final renamed = cam1.copyWith(name: 'Porch');
        expect(await controller.updateCamera(renamed), isNull);
        expect(controller.selectedCamera?.name, 'Porch');

        expect(await controller.deleteCamera(renamed), isNull);
        expect(controller.cameras, isEmpty);
        expect(controller.selectedCamera, isNull);
        expect(stopCalls, 1);
        controller.dispose();
      },
    );

    test(
      'returns error message and keeps previous state when save fails',
      () async {
        final controller = CameraController(
          loadCameras: () async => [cam1],
          saveCameras: (_) async => throw Exception('disk full'),
          loadLastSelectedId: () async => null,
          saveLastSelectedId: (_) async {},
          stopStream: () async {},
        );

        await controller.loadCameras();
        final error = await controller.addCamera(cam2);

        expect(error, isNotNull);
        expect(controller.cameras.length, 1);
        controller.dispose();
      },
    );
  });

  group('SplashScreen', () {
    testWidgets('cancels navigation timer safely when disposed early', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(nextScreen: Scaffold(body: Text('Next'))),
        ),
      );

      // Dispose SplashScreen before the navigation timer fires.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('Next'), findsNothing);
    });

    testWidgets('skips immediately when tapped', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(
            duration: Duration(seconds: 10),
            nextScreen: Scaffold(body: Text('Next')),
          ),
        ),
      );

      await tester.tap(find.byType(SplashScreen));
      await tester.pumpAndSettle();

      expect(find.text('Next'), findsOneWidget);
    });
  });

  group('CameraStorage', () {
    late _NonAtomicFileSecureStorage secureStorage;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      secureStorage = _NonAtomicFileSecureStorage();
      CameraStorage.setSecureStorageForTesting(secureStorage);
    });

    tearDown(() {
      CameraStorage.setSecureStorageForTesting(null);
    });

    test(
      'persists both username and password on non-atomic secure storage',
      () async {
        const cam1 = CameraModel(
          id: 'cam-1',
          name: 'Front Door',
          ipAddress: '192.168.1.20',
          port: 554,
          streamPath: 'stream1',
          username: 'tapo_user',
          password: 'tapo_password',
        );
        const cam2 = CameraModel(
          id: 'cam-2',
          name: 'Garage',
          ipAddress: '192.168.1.21',
          port: 8554,
          streamPath: 'stream2',
          username: 'garage_user',
          password: 'garage_password',
        );

        await CameraStorage.saveCameras([cam1, cam2]);
        final loaded = await CameraStorage.loadCameras();

        expect(loaded.length, 2);
        expect(loaded[0].username, 'tapo_user');
        expect(loaded[0].password, 'tapo_password');
        expect(loaded[1].username, 'garage_user');
        expect(loaded[1].password, 'garage_password');
      },
    );

    test(
      'deletes removed camera credentials and serializes concurrent saves',
      () async {
        const cam1 = CameraModel(
          id: 'cam-1',
          name: 'Living Room',
          ipAddress: '192.168.1.10',
          username: 'user1',
          password: 'pass1',
        );
        const cam2 = CameraModel(
          id: 'cam-2',
          name: 'Porch',
          ipAddress: '192.168.1.11',
          username: 'user2',
          password: 'pass2',
        );

        await Future.wait([
          CameraStorage.saveCameras([cam1, cam2]),
          CameraStorage.saveCameras([cam1]),
        ]);

        final loaded = await CameraStorage.loadCameras();
        expect(loaded.length, 1);
        expect(loaded.single.id, 'cam-1');
        expect(loaded.single.username, 'user1');
        expect(loaded.single.password, 'pass1');
        expect(secureStorage.rawStore.containsKey('camera_cam-2_username'), isFalse);
        expect(secureStorage.rawStore.containsKey('camera_cam-2_password'), isFalse);
      },
    );

    test(
      'migrates legacy preference credentials sequentially without losing usernames',
      () async {
        SharedPreferences.setMockInitialValues({
          CameraStorage.storageKey: jsonEncode([
            {
              'id': 'legacy-1',
              'name': 'Hallway',
              'ipAddress': '192.168.1.30',
              'port': 554,
              'streamPath': 'stream1',
              'username': 'legacy_u1',
              'password': 'legacy_p1',
            },
            {
              'id': 'legacy-2',
              'name': 'Yard',
              'ipAddress': '192.168.1.31',
              'port': 554,
              'streamPath': 'stream2',
              'username': 'legacy_u2',
              'password': 'legacy_p2',
            },
          ]),
        });

        final loaded = await CameraStorage.loadCameras();
        expect(loaded.length, 2);
        expect(loaded[0].username, 'legacy_u1');
        expect(loaded[0].password, 'legacy_p1');
        expect(loaded[1].username, 'legacy_u2');
        expect(loaded[1].password, 'legacy_p2');

        // Verify legacy secrets were scrubbed from preferences and persisted.
        final reloaded = await CameraStorage.loadCameras();
        expect(reloaded[0].username, 'legacy_u1');
        expect(reloaded[0].password, 'legacy_p1');
        expect(reloaded[1].username, 'legacy_u2');
        expect(reloaded[1].password, 'legacy_p2');

        final prefs = await SharedPreferences.getInstance();
        final storedJson = prefs.getString(CameraStorage.storageKey)!;
        expect(storedJson.contains('legacy_u1'), isFalse);
        expect(storedJson.contains('legacy_p1'), isFalse);
      },
    );
  });

  group('RtspStreamTracker', () {
    test(
      'suppresses transient startup errors and premature playing before media is ready',
      () {
        final state = ValueNotifier<StreamState>(const StreamState.idle());
        final observedStatuses = <StreamStatus>[];
        state.addListener(() => observedStatuses.add(state.value.status));

        final tracker = RtspStreamTracker(
          stateNotifier: state,
          onRequestReconnect: () {},
        );

        tracker.beginOpen(force: false);
        expect(state.value.status, StreamStatus.connecting);

        // Simulate media_kit emitting playing=true inside open() before START_FILE.
        tracker.beginPlayerOpen();
        tracker.onPlayerStateChanged(
          playing: true,
          buffering: false,
          hasMediaReady: false,
        );
        tracker.endPlayerOpen(
          playing: true,
          buffering: false,
          hasMediaReady: false,
        );
        expect(state.value.status, StreamStatus.connecting);

        // Simulate START_FILE buffering and a transient startup decoder/probe error.
        tracker.onPlayerStateChanged(
          playing: true,
          buffering: true,
          hasMediaReady: false,
        );
        tracker.onError('Error while decoding frame!');
        expect(state.value.status, StreamStatus.connecting);

        // Video dimensions arrive and buffering finishes -> transitions cleanly to playing.
        tracker.onPlayerStateChanged(
          playing: true,
          buffering: false,
          hasMediaReady: true,
        );
        expect(state.value.status, StreamStatus.playing);
        expect(observedStatuses, [
          StreamStatus.connecting,
          StreamStatus.playing,
        ]);

        // Transient decode error during live playback should not blank the video.
        tracker.onError('Non-monotonous DTS in output stream');
        expect(state.value.status, StreamStatus.playing);

        tracker.dispose();
        state.dispose();
      },
    );

    test(
      'surfaces connection errors when open fails fatally or completes before playing',
      () {
        final state = ValueNotifier<StreamState>(const StreamState.idle());
        var reconnectCalls = 0;
        final tracker = RtspStreamTracker(
          stateNotifier: state,
          onRequestReconnect: () => reconnectCalls++,
        );

        tracker.beginOpen(force: false);
        tracker.beginPlayerOpen();
        tracker.endPlayerOpen(
          playing: true,
          buffering: true,
          hasMediaReady: false,
        );

        // Transient network hint followed by EOF before ever playing.
        tracker.onError('tcp: Connection refused');
        expect(state.value.status, StreamStatus.connecting);

        tracker.onCompleted(true);
        expect(state.value.status, StreamStatus.error);
        expect(state.value.errorMessage, 'Stream error: tcp: Connection refused');
        expect(reconnectCalls, 0);

        // Fatal 'Failed to open' message surfaces immediately after open().
        tracker.beginOpen(force: true);
        tracker.beginPlayerOpen();
        tracker.endPlayerOpen(
          playing: true,
          buffering: true,
          hasMediaReady: false,
        );
        tracker.onError('Failed to open rtsp://***@192.168.1.20:554/stream1.');
        expect(state.value.status, StreamStatus.error);
        expect(
          state.value.errorMessage,
          'Stream error: Failed to open rtsp://***@192.168.1.20:554/stream1.',
        );

        tracker.dispose();
        state.dispose();
      },
    );

    test('ignores events emitted while stopping previous stream', () {
      final state = ValueNotifier<StreamState>(const StreamState.idle());
      final tracker = RtspStreamTracker(
        stateNotifier: state,
        onRequestReconnect: () {},
      );

      tracker.beginOpen(force: false);
      tracker.beginStopSection();
      tracker.onError('tcp: Interrupted');
      tracker.onCompleted(true);
      tracker.onPlayerStateChanged(
        playing: false,
        buffering: true,
        hasMediaReady: false,
      );
      tracker.endStopSection();

      expect(state.value.status, StreamStatus.connecting);

      tracker.dispose();
      state.dispose();
    });
  });
}

/// Models `flutter_secure_storage_windows` (DPAPI JSON file backend), where each
/// `write`/`delete` asynchronously reads, mutates, and overwrites a shared map.
class _NonAtomicFileSecureStorage extends FlutterSecureStorage {
  _NonAtomicFileSecureStorage();

  final Map<String, String> rawStore = {};

  Future<Map<String, String>> _load() async {
    await Future<void>.delayed(Duration.zero);
    return Map<String, String>.from(rawStore);
  }

  Future<void> _save(Map<String, String> next) async {
    await Future<void>.delayed(Duration.zero);
    rawStore
      ..clear()
      ..addAll(next);
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final map = await _load();
    return map[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final map = await _load();
    if (value == null) {
      map.remove(key);
    } else {
      map[key] = value;
    }
    await _save(map);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final map = await _load();
    map.remove(key);
    await _save(map);
  }
}
