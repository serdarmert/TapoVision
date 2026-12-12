import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/camera_controller.dart';
import '../models/camera_model.dart';
import '../services/recording_service.dart';
import '../services/rtsp_service.dart';
import '../services/snapshot_service.dart';
import '../services/window_service.dart';
import '../theme/colors.dart';
import '../widgets/add_camera_dialog.dart';
import '../widgets/camera_control_bar.dart';
import '../widgets/camera_list_sidebar.dart';
import '../widgets/recording_badge.dart';
import '../widgets/shortcuts_dialog.dart';
import '../widgets/status_indicator.dart';
import '../widgets/stream_view.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final CameraController _controller;
  bool _isFullScreen = false;
  bool _isPinned = false;
  bool _sidebarVisible = true;
  bool _takingSnapshot = false;

  @override
  void initState() {
    super.initState();
    _controller = CameraController();
    unawaited(_controller.loadCameras());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showSavedFileSnackBar({
    required String message,
    required VoidCallback onOpenFolder,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(label: 'Open folder', onPressed: onOpenFolder),
      ),
    );
  }

  Future<void> _addCamera() async {
    final result = await showDialog<CameraModel>(
      context: context,
      builder: (_) => const AddCameraDialog(),
    );
    if (!mounted || result == null) return;

    final error = await _controller.addCamera(result);
    if (error != null) _showError(error);
  }

  Future<void> _editCamera(CameraModel camera) async {
    final updatedCamera = await showDialog<CameraModel>(
      context: context,
      builder: (_) => AddCameraDialog(camera: camera),
    );
    if (!mounted || updatedCamera == null) return;

    final error = await _controller.updateCamera(updatedCamera);
    if (error != null) _showError(error);
  }

  Future<void> _deleteCamera(CameraModel camera) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove camera?'),
        content: Text('“${camera.name}” will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    final error = await _controller.deleteCamera(camera);
    if (error != null) _showError(error);
  }

  Future<void> _toggleStreamQuality(CameraModel camera) async {
    final nextPath = camera.normalizedStreamPath == 'stream1'
        ? 'stream2'
        : 'stream1';
    final error = await _controller.updateCamera(
      camera.copyWith(streamPath: nextPath),
    );
    if (error != null) _showError(error);
  }

  Future<void> _toggleFullScreen() async {
    final next = !_isFullScreen;
    setState(() => _isFullScreen = next);
    try {
      await WindowService.setFullScreen(next);
    } catch (_) {
      // Keep UI focus mode active even if window_manager is unavailable.
    }
  }

  Future<void> _exitFullScreen() async {
    if (!_isFullScreen) return;
    await _toggleFullScreen();
  }

  Future<void> _togglePinOnTop() async {
    final next = !_isPinned;
    setState(() => _isPinned = next);
    try {
      await WindowService.setAlwaysOnTop(next);
    } catch (_) {}
  }

  void _toggleSidebar() {
    setState(() => _sidebarVisible = !_sidebarVisible);
  }

  Future<void> _reorderCameras(int oldIndex, int newIndex) async {
    final error = await _controller.reorderCameras(oldIndex, newIndex);
    if (error != null) _showError(error);
  }

  Future<void> _toggleRecording(CameraModel camera) async {
    final rtsp = RtspService.instance;
    try {
      if (rtsp.recording.isRecording) {
        final savedPath = await rtsp.stopRecording();
        if (!mounted || savedPath == null) return;
        final savedFile = File(savedPath);
        _showSavedFileSnackBar(
          message: 'Recording saved: $savedPath',
          onOpenFolder: () => unawaited(
            RecordingService.openRecordingsFolder(directory: savedFile.parent),
          ),
        );
      } else {
        final startedPath = await rtsp.startRecording(camera.name);
        if (!mounted) return;
        if (startedPath == null) {
          _showError('Could not start recording while stream is not active.');
        }
      }
    } catch (error) {
      _showError('Recording error: $error');
    }
  }

  Future<void> _takeSnapshot(CameraModel camera) async {
    if (_takingSnapshot) return;
    setState(() => _takingSnapshot = true);
    try {
      final pngBytes = await RtspService.instance.takeSnapshot();
      if (!mounted) return;
      if (pngBytes == null || pngBytes.isEmpty) {
        _showError('Could not capture snapshot while stream is not playing.');
        return;
      }
      final file = await SnapshotService.saveSnapshot(
        pngBytes: pngBytes,
        cameraName: camera.name,
      );
      _showSavedFileSnackBar(
        message: 'Snapshot saved: ${file.path}',
        onOpenFolder: () => unawaited(
          SnapshotService.openSnapshotsFolder(directory: file.parent),
        ),
      );
    } catch (error) {
      _showError('Could not save snapshot: $error');
    } finally {
      if (mounted) setState(() => _takingSnapshot = false);
    }
  }

  void _showShortcutsDialog() {
    showDialog<void>(context: context, builder: (_) => const ShortcutsDialog());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final selected = _controller.selectedCamera;
        return CallbackShortcuts(
          bindings: _buildShortcuts(selected),
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: AppColors.background,
              body: SafeArea(
                child: _isFullScreen && selected != null
                    ? _buildFullScreenViewer(selected)
                    : Row(
                        children: [
                          if (_sidebarVisible)
                            CameraListSidebar(
                              cameras: _controller.cameras,
                              selectedCamera: selected,
                              loading: _controller.loading,
                              loadError: _controller.loadError,
                              onRetryLoad: () =>
                                  unawaited(_controller.loadCameras()),
                              onAddCamera: _addCamera,
                              onSelectCamera: _controller.selectCamera,
                              onEditCamera: _editCamera,
                              onDeleteCamera: _deleteCamera,
                              onReorderCameras: _reorderCameras,
                            ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                20,
                                24,
                                22,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildHeader(selected),
                                  const SizedBox(height: 20),
                                  Expanded(child: _buildViewer(selected)),
                                  if (selected != null) ...[
                                    const SizedBox(height: 14),
                                    CameraControlBar(
                                      camera: selected,
                                      takingSnapshot: _takingSnapshot,
                                      onToggleQuality: () => unawaited(
                                        _toggleStreamQuality(selected),
                                      ),
                                      onToggleRecording: () =>
                                          unawaited(_toggleRecording(selected)),
                                      onTakeSnapshot: () =>
                                          unawaited(_takeSnapshot(selected)),
                                      onToggleFullScreen: () =>
                                          unawaited(_toggleFullScreen()),
                                      onEditCamera: () => _editCamera(selected),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(CameraModel? selected) {
    return {
      const SingleActivator(LogicalKeyboardKey.arrowUp):
          _controller.selectPrevious,
      const SingleActivator(LogicalKeyboardKey.arrowDown):
          _controller.selectNext,
      const SingleActivator(LogicalKeyboardKey.keyM): () {
        if (selected != null) unawaited(RtspService.instance.toggleMute());
      },
      const SingleActivator(LogicalKeyboardKey.keyR): () {
        if (selected != null) unawaited(RtspService.instance.reconnect());
      },
      const SingleActivator(LogicalKeyboardKey.keyS): () {
        if (selected != null) unawaited(_takeSnapshot(selected));
      },
      const SingleActivator(LogicalKeyboardKey.keyV): () {
        if (selected != null) unawaited(_toggleRecording(selected));
      },
      const SingleActivator(LogicalKeyboardKey.keyP): () =>
          unawaited(_togglePinOnTop()),
      const SingleActivator(LogicalKeyboardKey.keyB): _toggleSidebar,
      const SingleActivator(LogicalKeyboardKey.f1): _showShortcutsDialog,
      const SingleActivator(LogicalKeyboardKey.f11): () =>
          unawaited(_toggleFullScreen()),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          unawaited(_exitFullScreen()),
    };
  }

  Widget _buildFullScreenViewer(CameraModel selected) {
    final rtsp = RtspService.instance;
    return Stack(
      fit: StackFit.expand,
      children: [
        StreamView(
          rtspUrl: selected.rtspUrl,
          onDoubleTap: () => unawaited(_exitFullScreen()),
        ),
        Positioned(
          top: 16,
          left: 16,
          child: ValueListenableBuilder<RecordingState>(
            valueListenable: rtsp.recordingListenable,
            builder: (context, rec, _) =>
                rec.isRecording && rec.startedAt != null
                ? RecordingBadge(startedAt: rec.startedAt!)
                : const SizedBox.shrink(),
          ),
        ),
        Positioned(
          top: 16,
          right: 16,
          child: Material(
            color: AppColors.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<RecordingState>(
                  valueListenable: rtsp.recordingListenable,
                  builder: (context, rec, _) => IconButton(
                    tooltip: rec.isRecording
                        ? 'Stop recording (V)'
                        : 'Start recording (V)',
                    onPressed: () => unawaited(_toggleRecording(selected)),
                    icon: Icon(
                      rec.isRecording
                          ? Icons.stop_circle_outlined
                          : Icons.fiber_manual_record_outlined,
                      size: 18,
                      color: rec.isRecording ? AppColors.error : null,
                    ),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: rtsp.mutedListenable,
                  builder: (context, muted, _) => IconButton(
                    tooltip: muted ? 'Unmute (M)' : 'Mute (M)',
                    onPressed: () => unawaited(rtsp.toggleMute()),
                    icon: Icon(
                      muted
                          ? Icons.volume_off_outlined
                          : Icons.volume_up_outlined,
                      size: 18,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Save snapshot (S)',
                  onPressed: _takingSnapshot
                      ? null
                      : () => unawaited(_takeSnapshot(selected)),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Exit fullscreen (Esc / F11)',
                  onPressed: () => unawaited(_exitFullScreen()),
                  icon: const Icon(Icons.fullscreen_exit, size: 19),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(CameraModel? selected) {
    final rtsp = RtspService.instance;
    return Row(
      children: [
        IconButton(
          tooltip: _sidebarVisible ? 'Hide sidebar (B)' : 'Show sidebar (B)',
          visualDensity: VisualDensity.compact,
          onPressed: _toggleSidebar,
          icon: Icon(
            _sidebarVisible ? Icons.view_sidebar_outlined : Icons.view_sidebar,
            size: 19,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selected?.name ?? 'Camera overview',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                selected == null
                    ? 'Add a camera to start monitoring.'
                    : 'Live view  ·  ${selected.ipAddress}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        ValueListenableBuilder<RecordingState>(
          valueListenable: rtsp.recordingListenable,
          builder: (context, rec, _) => rec.isRecording && rec.startedAt != null
              ? Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: RecordingBadge(startedAt: rec.startedAt!),
                )
              : const SizedBox.shrink(),
        ),
        if (selected != null) ...[
          ValueListenableBuilder<StreamState>(
            valueListenable: rtsp.stateListenable,
            builder: (context, streamState, _) =>
                StatusIndicator(status: streamState.status),
          ),
          const SizedBox(width: 8),
        ],
        IconButton(
          tooltip: _isPinned ? 'Unpin window (P)' : 'Pin window on top (P)',
          visualDensity: VisualDensity.compact,
          onPressed: () => unawaited(_togglePinOnTop()),
          icon: Icon(
            _isPinned ? Icons.push_pin : Icons.push_pin_outlined,
            size: 18,
            color: _isPinned ? AppColors.accent : AppColors.textSecondary,
          ),
        ),
        IconButton(
          tooltip: 'Keyboard shortcuts (F1)',
          visualDensity: VisualDensity.compact,
          onPressed: _showShortcutsDialog,
          icon: const Icon(
            Icons.help_outline,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildViewer(CameraModel? selected) {
    if (selected == null) {
      return Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFF17232B),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.videocam_outlined,
                  color: AppColors.accent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Your monitoring space',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 5),
              const Text(
                'Add a camera to see its live stream here.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _addCamera,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add camera'),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: StreamView(
        rtspUrl: selected.rtspUrl,
        onDoubleTap: () => unawaited(_toggleFullScreen()),
      ),
    );
  }
}
