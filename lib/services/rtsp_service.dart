import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recording_service.dart';

enum StreamStatus { idle, connecting, playing, buffering, reconnecting, error }

class StreamState {
  final StreamStatus status;
  final String? errorMessage;

  const StreamState({required this.status, this.errorMessage});

  const StreamState.idle() : this(status: StreamStatus.idle);
}

class RecordingState {
  final bool isRecording;
  final String? outputPath;
  final DateTime? startedAt;

  const RecordingState({
    required this.isRecording,
    this.outputPath,
    this.startedAt,
  });

  const RecordingState.idle() : this(isRecording: false);
}

/// Tracks RTSP connection lifecycle and suppresses transient startup errors
/// emitted by libmpv before the first media frame is ready.
@visibleForTesting
class RtspStreamTracker {
  RtspStreamTracker({
    required ValueNotifier<StreamState> stateNotifier,
    required VoidCallback onRequestReconnect,
    VoidCallback? onClearResolution,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration stallThreshold = const Duration(seconds: 12),
    Duration recoveryCooldown = const Duration(seconds: 30),
  }) : _state = stateNotifier,
       _onRequestReconnect = onRequestReconnect,
       _onClearResolution = onClearResolution,
       _connectTimeout = connectTimeout,
       _stallThreshold = stallThreshold,
       _recoveryCooldown = recoveryCooldown;

  final ValueNotifier<StreamState> _state;
  final VoidCallback _onRequestReconnect;
  final VoidCallback? _onClearResolution;
  final Duration _connectTimeout;
  final Duration _stallThreshold;
  final Duration _recoveryCooldown;

  Timer? _connectTimer;
  Timer? _stallTimer;
  Timer? _reconnectTimer;
  DateTime? _lastRecovery;
  String? _pendingErrorMessage;
  bool _isOpening = false;
  bool _ignoringStopEvents = false;
  bool _hasPlayedCurrentOpen = false;
  bool _disposed = false;

  static bool _isFatalOpenError(String sanitizedMessage) {
    return sanitizedMessage.startsWith('Failed to open ');
  }

  void markReconnecting() {
    if (_disposed) return;
    _setState(const StreamState(status: StreamStatus.reconnecting));
  }

  void beginOpen({required bool force}) {
    if (_disposed) return;
    cancelTimers();
    _hasPlayedCurrentOpen = false;
    _pendingErrorMessage = null;
    _setState(
      StreamState(
        status: force ? StreamStatus.reconnecting : StreamStatus.connecting,
      ),
    );
  }

  void beginStopSection() {
    _ignoringStopEvents = true;
  }

  void endStopSection() {
    _ignoringStopEvents = false;
  }

  void beginPlayerOpen() {
    if (_disposed) return;
    _isOpening = true;
    _pendingErrorMessage = null;
    _startConnectTimer();
  }

  void endPlayerOpen({
    required bool playing,
    required bool buffering,
    required bool hasMediaReady,
  }) {
    _isOpening = false;
    onPlayerStateChanged(
      playing: playing,
      buffering: buffering,
      hasMediaReady: hasMediaReady,
    );
  }

  void failOpen() {
    _isOpening = false;
    _ignoringStopEvents = false;
    _cancelConnectTimer();
    if (_disposed) return;
    _setState(
      const StreamState(
        status: StreamStatus.error,
        errorMessage: 'Unable to connect to camera stream.',
      ),
    );
  }

  void resetToIdle() {
    cancelTimers();
    _hasPlayedCurrentOpen = false;
    _pendingErrorMessage = null;
    if (_disposed) return;
    _setState(const StreamState.idle());
  }

  void onPlayerStateChanged({
    required bool playing,
    required bool buffering,
    required bool hasMediaReady,
  }) {
    if (_disposed || _ignoringStopEvents || _isOpening) return;

    if (!buffering) {
      _cancelStallTimer();
      if (playing && hasMediaReady) {
        _cancelConnectTimer();
        _hasPlayedCurrentOpen = true;
        _pendingErrorMessage = null;
        _setState(const StreamState(status: StreamStatus.playing));
      }
      return;
    }

    if (_state.value.status == StreamStatus.error) return;
    if (_state.value.status != StreamStatus.connecting &&
        _state.value.status != StreamStatus.reconnecting) {
      _setState(const StreamState(status: StreamStatus.buffering));
      _restartStallTimer();
    }
  }

  void onCompleted(bool completed) {
    if (!completed || _disposed || _ignoringStopEvents || _isOpening) return;
    if (!_hasPlayedCurrentOpen) {
      cancelTimers();
      _onClearResolution?.call();
      final pending = _pendingErrorMessage;
      _setState(
        StreamState(
          status: StreamStatus.error,
          errorMessage: pending != null
              ? 'Stream error: $pending'
              : 'Unable to connect to camera stream.',
        ),
      );
      return;
    }
    debugPrint('Camera stream ended unexpectedly; scheduling reconnect.');
    _scheduleRecovery(reason: 'stream ended');
  }

  void onError(String sanitizedMessage) {
    if (_disposed || _ignoringStopEvents || sanitizedMessage.isEmpty) return;
    _pendingErrorMessage = sanitizedMessage;

    final status = _state.value.status;
    if (status == StreamStatus.connecting ||
        status == StreamStatus.reconnecting) {
      // Ignore transient startup decoder/probe errors while libmpv is still
      // connecting; only surface immediately if libmpv aborted opening.
      if (!_isOpening &&
          !_hasPlayedCurrentOpen &&
          _isFatalOpenError(sanitizedMessage)) {
        cancelTimers();
        _onClearResolution?.call();
        _setState(
          StreamState(
            status: StreamStatus.error,
            errorMessage: 'Stream error: $sanitizedMessage',
          ),
        );
      }
      return;
    }

    if (status == StreamStatus.error &&
        (_state.value.errorMessage == null ||
            _state.value.errorMessage ==
                'Unable to connect to camera stream.')) {
      _setState(
        StreamState(
          status: StreamStatus.error,
          errorMessage: 'Stream error: $sanitizedMessage',
        ),
      );
    }
  }

  void cancelTimers() {
    _cancelConnectTimer();
    _cancelStallTimer();
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void dispose() {
    _disposed = true;
    cancelTimers();
  }

  void _startConnectTimer() {
    _cancelConnectTimer();
    _connectTimer = Timer(_connectTimeout, () {
      if (_disposed) return;
      if (_state.value.status == StreamStatus.connecting ||
          _state.value.status == StreamStatus.reconnecting) {
        final pending = _pendingErrorMessage;
        _setState(
          StreamState(
            status: StreamStatus.error,
            errorMessage: pending != null
                ? 'Stream error: $pending'
                : 'Connection timed out. Check that the camera is online and reachable.',
          ),
        );
      }
    });
  }

  void _cancelConnectTimer() {
    _connectTimer?.cancel();
    _connectTimer = null;
  }

  void _restartStallTimer() {
    _cancelStallTimer();
    _stallTimer = Timer(_stallThreshold, () {
      if (_disposed) return;
      _scheduleRecovery(reason: 'prolonged buffering');
    });
  }

  void _cancelStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _scheduleRecovery({required String reason}) {
    if (_disposed) return;

    final now = DateTime.now();
    final lastRecovery = _lastRecovery;
    if (lastRecovery != null) {
      final elapsed = now.difference(lastRecovery);
      if (elapsed < _recoveryCooldown) {
        _setState(const StreamState(status: StreamStatus.reconnecting));
        _reconnectTimer?.cancel();
        _reconnectTimer = Timer(
          _recoveryCooldown - elapsed,
          () => _scheduleRecovery(reason: reason),
        );
        return;
      }
    }

    _lastRecovery = now;
    debugPrint('Reconnecting camera stream after $reason.');
    _onRequestReconnect();
  }

  void _setState(StreamState next) {
    if (_disposed) return;
    if (_state.value.status == next.status &&
        _state.value.errorMessage == next.errorMessage) {
      return;
    }
    _state.value = next;
  }
}

/// Owns the application's single RTSP player and serializes stream changes.
class RtspService {
  RtspService._() {
    player = Player();
    videoController = VideoController(player);
    _tracker = RtspStreamTracker(
      stateNotifier: _state,
      onRequestReconnect: () {
        final url = _requestedUrl;
        if (url != null && !_closing && !_disposed) {
          unawaited(_enqueueOpen(url, force: true));
        }
      },
      onClearResolution: () => _setResolution(null),
    );
    _operations = _configureNativePlayer();
    _loadAudioPreferences();
    _bufferingSubscription = player.stream.buffering.listen(_onBuffering);
    _playingSubscription = player.stream.playing.listen(_onPlaying);
    _completedSubscription = player.stream.completed.listen(_onCompleted);
    _errorSubscription = player.stream.error.listen(_onError);
    _widthSubscription = player.stream.width.listen((_) => _updateResolution());
    _heightSubscription = player.stream.height.listen(
      (_) => _updateResolution(),
    );
    _tracksSubscription = player.stream.tracks.listen(
      (_) => _syncPlaybackState(),
    );
  }

  static RtspService? _instance;

  static RtspService get instance => _instance ??= RtspService._();

  static Future<void> shutdownIfCreated() async {
    await _instance?._shutdown();
    _instance = null;
  }

  static Future<void> stopIfCreated() async {
    await _instance?._stop();
  }

  static const String _mutedPrefKey = 'stream_muted';
  static const String _volumePrefKey = 'stream_volume';

  static final RegExp _credentialUriPattern = RegExp(
    r'([a-zA-Z][a-zA-Z0-9+.-]*://)([^/\s@]+)@',
  );

  /// Redacts embedded user:pass credentials from URLs in player error strings.
  static String sanitizeErrorMessage(String message) {
    return message.trim().replaceAllMapped(
      _credentialUriPattern,
      (match) => '${match.group(1)}***@',
    );
  }

  late final Player player;
  late final VideoController videoController;
  late final RtspStreamTracker _tracker;
  late final StreamSubscription<bool> _bufferingSubscription;
  late final StreamSubscription<bool> _playingSubscription;
  late final StreamSubscription<bool> _completedSubscription;
  late final StreamSubscription<String> _errorSubscription;
  late final StreamSubscription<int?> _widthSubscription;
  late final StreamSubscription<int?> _heightSubscription;
  late final StreamSubscription<Tracks> _tracksSubscription;

  final ValueNotifier<StreamState> _state = ValueNotifier<StreamState>(
    const StreamState.idle(),
  );
  final ValueNotifier<bool> _muted = ValueNotifier<bool>(false);
  final ValueNotifier<double> _volume = ValueNotifier<double>(100);
  final ValueNotifier<Size?> _resolution = ValueNotifier<Size?>(null);
  final ValueNotifier<RecordingState> _recording =
      ValueNotifier<RecordingState>(const RecordingState.idle());

  ValueListenable<StreamState> get stateListenable => _state;
  StreamState get state => _state.value;

  ValueListenable<bool> get mutedListenable => _muted;
  bool get muted => _muted.value;

  ValueListenable<double> get volumeListenable => _volume;
  double get volume => _volume.value;

  ValueListenable<Size?> get resolutionListenable => _resolution;
  Size? get resolution => _resolution.value;

  ValueListenable<RecordingState> get recordingListenable => _recording;
  RecordingState get recording => _recording.value;

  Future<void> _operations = Future<void>.value();
  String? _requestedUrl;
  String? _currentUrl;
  bool _closing = false;
  bool _disposed = false;

  double get _effectiveVolume => _muted.value ? 0 : _volume.value;

  Future<void> _configureNativePlayer() async {
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    try {
      // Prefer TCP transport for RTSP to avoid UDP packet loss / gray frames.
      await platform.setProperty('rtsp-transport', 'tcp');
      await platform.setProperty('network-timeout', '10');
    } catch (error) {
      debugPrint('Could not apply RTSP player options: $error');
    }
  }

  void _loadAudioPreferences() {
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) async {
            if (_closing || _disposed) return;
            final savedMuted = prefs.getBool(_mutedPrefKey) ?? false;
            final savedVolume = (prefs.getDouble(_volumePrefKey) ?? 100).clamp(
              0.0,
              100.0,
            );
            _muted.value = savedMuted;
            _volume.value = savedVolume;
            await player.setVolume(_effectiveVolume);
          })
          .catchError((Object _) {}),
    );
  }

  Future<void> open(String url) {
    _requestedUrl = url;
    return _enqueueOpen(url);
  }

  Future<void> reconnect() {
    final url = _requestedUrl;
    if (url == null || _closing || _disposed) return Future<void>.value();
    _tracker.markReconnecting();
    return _enqueueOpen(url, force: true);
  }

  Future<void> toggleMute() => setMuted(!_muted.value);

  Future<void> setMuted(bool muted) async {
    if (_closing || _disposed) return;
    _muted.value = muted;
    if (!muted && _volume.value <= 0) {
      _volume.value = 100;
    }
    try {
      await player.setVolume(_effectiveVolume);
    } catch (error) {
      debugPrint('Unable to update player volume (${error.runtimeType}).');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_mutedPrefKey, muted);
      await prefs.setDouble(_volumePrefKey, _volume.value);
    } catch (_) {}
  }

  Future<void> setVolume(double value) async {
    if (_closing || _disposed) return;
    final clamped = value.clamp(0.0, 100.0);
    _volume.value = clamped;
    _muted.value = clamped <= 0;
    try {
      await player.setVolume(_effectiveVolume);
    } catch (error) {
      debugPrint('Unable to update player volume (${error.runtimeType}).');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_volumePrefKey, clamped);
      await prefs.setBool(_mutedPrefKey, _muted.value);
    } catch (_) {}
  }

  Future<Uint8List?> takeSnapshot() async {
    if (_closing || _disposed || _currentUrl == null) return null;
    try {
      return await player.screenshot(format: 'image/png');
    } catch (error) {
      debugPrint('Unable to capture snapshot (${error.runtimeType}).');
      return null;
    }
  }

  /// Starts lossless remux recording of the active stream using libmpv's
  /// `stream-record` property. Returns the output file path on success.
  Future<String?> startRecording(String cameraName) async {
    if (_closing || _disposed || _currentUrl == null) return null;
    if (_recording.value.isRecording) return _recording.value.outputPath;
    final platform = player.platform;
    if (platform is! NativePlayer) return null;

    final file = await RecordingService.prepareRecordingFile(
      cameraName: cameraName,
    );
    await platform.setProperty('stream-record', file.path);
    _recording.value = RecordingState(
      isRecording: true,
      outputPath: file.path,
      startedAt: DateTime.now(),
    );
    return file.path;
  }

  /// Stops active recording and returns the saved file path (if any).
  Future<String?> stopRecording() async {
    final activePath = _recording.value.outputPath;
    if (!_recording.value.isRecording) return null;
    final platform = player.platform;
    try {
      if (platform is NativePlayer) {
        await platform.setProperty('stream-record', '');
      }
    } catch (error) {
      debugPrint('Error stopping stream recording: $error');
    } finally {
      if (!_disposed) {
        _recording.value = const RecordingState.idle();
      }
    }
    return activePath;
  }

  Future<void> _enqueueOpen(String url, {bool force = false}) {
    _operations = _operations
        .catchError((Object _) {})
        .then((_) async {
          if (_closing ||
              _requestedUrl != url ||
              (!force && _currentUrl == url)) {
            return;
          }
          await stopRecording();
          _setResolution(null);
          _tracker.beginOpen(force: force);
          if (_currentUrl != null || force) {
            _tracker.beginStopSection();
            try {
              await player.stop();
            } finally {
              _tracker.endStopSection();
            }
            _currentUrl = null;
          }
          _tracker.beginPlayerOpen();
          try {
            await player.open(Media(url));
            await player.setVolume(_effectiveVolume);
            _currentUrl = url;
          } finally {
            if (_requestedUrl == url && !_closing && !_disposed) {
              _tracker.endPlayerOpen(
                playing: player.state.playing,
                buffering: player.state.buffering,
                hasMediaReady: _hasMediaReady,
              );
            }
          }
          _updateResolution();
        })
        .catchError((Object error, StackTrace stackTrace) {
          _tracker.failOpen();
          debugPrint('Unable to open camera stream (${error.runtimeType}).');
        });
    return _operations;
  }

  Future<void> _stop() {
    _requestedUrl = null;
    _setResolution(null);
    _tracker.resetToIdle();
    _operations = _operations.catchError((Object _) {}).then((_) async {
      await stopRecording();
      if (_closing || _currentUrl == null) return;
      _tracker.beginStopSection();
      try {
        await player.stop();
      } finally {
        _tracker.endStopSection();
      }
      _currentUrl = null;
    });
    return _operations;
  }

  Future<void> _shutdown() async {
    if (_disposed) return;
    _closing = true;
    _requestedUrl = null;
    _currentUrl = null;
    _tracker.dispose();

    await Future.wait([
      _bufferingSubscription.cancel(),
      _playingSubscription.cancel(),
      _completedSubscription.cancel(),
      _errorSubscription.cancel(),
      _widthSubscription.cancel(),
      _heightSubscription.cancel(),
      _tracksSubscription.cancel(),
    ]);

    try {
      await stopRecording();
      // Dispose directly instead of waiting on queued opens or a redundant stop().
      await player.dispose();
    } finally {
      _state.dispose();
      _muted.dispose();
      _volume.dispose();
      _resolution.dispose();
      _recording.dispose();
      _disposed = true;
    }
  }

  bool get _hasMediaReady {
    final w = player.state.width;
    final h = player.state.height;
    if (w != null && h != null && w > 0 && h > 0) return true;
    final tracks = player.state.tracks;
    return tracks.audio.length > 2 && tracks.video.length <= 2;
  }

  void _setResolution(Size? next) {
    if (_disposed || _closing) return;
    if (_resolution.value == next) return;
    _resolution.value = next;
  }

  void _updateResolution() {
    if (_closing || _disposed || _requestedUrl == null) return;
    final w = player.state.width;
    final h = player.state.height;
    if (w != null && h != null && w > 0 && h > 0) {
      _setResolution(Size(w.toDouble(), h.toDouble()));
    }
    _syncPlaybackState();
  }

  void _syncPlaybackState() {
    if (_closing || _disposed || _requestedUrl == null) return;
    _tracker.onPlayerStateChanged(
      playing: player.state.playing,
      buffering: player.state.buffering,
      hasMediaReady: _hasMediaReady,
    );
  }

  void _onPlaying(bool playing) {
    if (_closing || _disposed || _requestedUrl == null) return;
    _tracker.onPlayerStateChanged(
      playing: playing,
      buffering: player.state.buffering,
      hasMediaReady: _hasMediaReady,
    );
    _updateResolution();
  }

  void _onCompleted(bool completed) {
    if (_closing || _disposed || _requestedUrl == null) return;
    _tracker.onCompleted(completed);
  }

  void _onError(String message) {
    if (_closing || _disposed || _requestedUrl == null || message.trim().isEmpty) {
      return;
    }
    final sanitized = sanitizeErrorMessage(message);
    debugPrint('RTSP player error: $sanitized');
    _tracker.onError(sanitized);
  }

  void _onBuffering(bool buffering) {
    if (_closing || _disposed || _requestedUrl == null) return;
    _tracker.onPlayerStateChanged(
      playing: player.state.playing,
      buffering: buffering,
      hasMediaReady: _hasMediaReady,
    );
  }
}
