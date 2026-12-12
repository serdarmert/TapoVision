import 'dart:async';
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'rtsp_service.dart';

class WindowStateModel {
  final double width;
  final double height;
  final double left;
  final double top;

  const WindowStateModel({
    required this.width,
    required this.height,
    required this.left,
    required this.top,
  });
}

class WindowService extends WindowListener {
  WindowService._();

  static final WindowService _instance = WindowService._();
  static bool _isClosing = false;

  static const double _minWidth = 1100;
  static const double _minHeight = 700;
  static const double _defaultWidth = 1280;
  static const double _defaultHeight = 760;
  static const double _defaultLeft = 100;
  static const double _defaultTop = 80;

  static Future<void> initialize() async {
    await windowManager.ensureInitialized();
    windowManager.addListener(_instance);
    await windowManager.setPreventClose(true);
  }

  static Future<void> show() async {
    final savedWindow = await loadWindowState();
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        size: Size(savedWindow.width, savedWindow.height),
        minimumSize: const Size(_minWidth, _minHeight),
        title: 'TapoVision',
      ),
    );
    await windowManager.setPosition(Offset(savedWindow.left, savedWindow.top));
    await windowManager.show();
    await windowManager.focus();
  }

  static Future<bool> setFullScreen(bool fullScreen) async {
    await windowManager.setFullScreen(fullScreen);
    return windowManager.isFullScreen();
  }

  static Future<bool> toggleFullScreen() async {
    final current = await windowManager.isFullScreen();
    await windowManager.setFullScreen(!current);
    return !current;
  }

  static Future<bool> setAlwaysOnTop(bool alwaysOnTop) async {
    await windowManager.setAlwaysOnTop(alwaysOnTop);
    return windowManager.isAlwaysOnTop();
  }

  static Future<void> saveWindowState({
    required double width,
    required double height,
    required double left,
    required double top,
  }) async {
    if (!_isValidBounds(width: width, height: height, left: left, top: top)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setDouble('window_width', width),
      prefs.setDouble('window_height', height),
      prefs.setDouble('window_left', left),
      prefs.setDouble('window_top', top),
    ]);
  }

  static Future<WindowStateModel> loadWindowState() async {
    final prefs = await SharedPreferences.getInstance();
    final width = prefs.getDouble('window_width') ?? _defaultWidth;
    final height = prefs.getDouble('window_height') ?? _defaultHeight;
    final left = prefs.getDouble('window_left') ?? _defaultLeft;
    final top = prefs.getDouble('window_top') ?? _defaultTop;

    if (!_isValidBounds(width: width, height: height, left: left, top: top)) {
      return const WindowStateModel(
        width: _defaultWidth,
        height: _defaultHeight,
        left: _defaultLeft,
        top: _defaultTop,
      );
    }

    return WindowStateModel(
      width: width < _minWidth ? _minWidth : width,
      height: height < _minHeight ? _minHeight : height,
      left: left,
      top: top,
    );
  }

  /// Guards against Windows minimized sentinel coordinates (e.g. -32000) and
  /// disconnected monitor offsets that would place the window unreachable.
  static bool _isValidBounds({
    required double width,
    required double height,
    required double left,
    required double top,
  }) {
    if (!width.isFinite ||
        !height.isFinite ||
        !left.isFinite ||
        !top.isFinite) {
      return false;
    }
    if (width < 400 || height < 300) return false;
    if (left < -4000 || left > 10000 || top < -2000 || top > 6000) {
      return false;
    }
    return true;
  }

  @override
  void onWindowClose() {
    unawaited(_closeCleanly());
  }

  Future<void> _closeCleanly() async {
    if (_isClosing) return;
    _isClosing = true;

    Size? size;
    Offset? position;
    try {
      final isMinimized = await windowManager.isMinimized();
      if (!isMinimized) {
        final bounds = await (
          windowManager.getSize(),
          windowManager.getPosition(),
        ).wait;
        size = bounds.$1;
        position = bounds.$2;
      }
      // Hide immediately so closing feels instant while cleanup finishes.
      await windowManager.hide();
    } catch (_) {}

    try {
      await Future.wait([
        if (size != null && position != null)
          saveWindowState(
            width: size.width,
            height: size.height,
            left: position.dx,
            top: position.dy,
          ).catchError((Object _) {}),
        RtspService.shutdownIfCreated()
            .timeout(const Duration(milliseconds: 1200))
            .catchError((Object _) {}),
      ]);
    } finally {
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    }
  }
}
