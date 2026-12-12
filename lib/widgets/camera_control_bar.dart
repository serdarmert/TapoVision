import 'dart:async';

import 'package:flutter/material.dart';

import '../models/camera_model.dart';
import '../services/rtsp_service.dart';
import '../theme/colors.dart';

class CameraControlBar extends StatelessWidget {
  const CameraControlBar({
    super.key,
    required this.camera,
    required this.takingSnapshot,
    required this.onToggleQuality,
    required this.onToggleRecording,
    required this.onTakeSnapshot,
    required this.onToggleFullScreen,
    required this.onEditCamera,
  });

  final CameraModel camera;
  final bool takingSnapshot;
  final VoidCallback onToggleQuality;
  final VoidCallback onToggleRecording;
  final VoidCallback onTakeSnapshot;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onEditCamera;

  @override
  Widget build(BuildContext context) {
    final isHd = camera.normalizedStreamPath == 'stream1';
    final rtsp = RtspService.instance;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_tethering, color: AppColors.accent, size: 17),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              camera.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const _MetaDivider(),
          Text(
            camera.displayEndpoint,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10,
            ),
          ),
          ValueListenableBuilder<Size?>(
            valueListenable: rtsp.resolutionListenable,
            builder: (context, resolution, _) {
              if (resolution == null) return const SizedBox.shrink();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _MetaDivider(),
                  Text(
                    '${resolution.width.round()}×${resolution.height.round()}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: isHd
                ? 'Switch to low bandwidth (stream2)'
                : 'Switch to high quality (stream1)',
            child: InkWell(
              onTap: onToggleQuality,
              borderRadius: BorderRadius.circular(7),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isHd
                      ? const Color(0xFF122630)
                      : const Color(0xFF1E252E),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: isHd
                        ? const Color(0xFF245365)
                        : const Color(0xFF2E3845),
                  ),
                ),
                child: Text(
                  isHd ? 'HD' : 'SD',
                  style: TextStyle(
                    color: isHd ? AppColors.accent : AppColors.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder<bool>(
            valueListenable: rtsp.mutedListenable,
            builder: (context, muted, _) => ValueListenableBuilder<double>(
              valueListenable: rtsp.volumeListenable,
              builder: (context, volume, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: muted ? 'Unmute (M)' : 'Mute (M)',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(rtsp.toggleMute()),
                    icon: Icon(
                      muted || volume <= 0
                          ? Icons.volume_off_outlined
                          : volume < 50
                          ? Icons.volume_down_outlined
                          : Icons.volume_up_outlined,
                      size: 17,
                    ),
                  ),
                  SizedBox(
                    width: 72,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2.5,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 11,
                        ),
                      ),
                      child: Slider(
                        value: muted ? 0 : volume,
                        min: 0,
                        max: 100,
                        onChanged: (value) => unawaited(rtsp.setVolume(value)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<RecordingState>(
            valueListenable: rtsp.recordingListenable,
            builder: (context, rec, _) => IconButton(
              tooltip: rec.isRecording
                  ? 'Stop recording (V)'
                  : 'Start recording (V)',
              visualDensity: VisualDensity.compact,
              onPressed: onToggleRecording,
              icon: Icon(
                rec.isRecording
                    ? Icons.stop_circle_outlined
                    : Icons.fiber_manual_record_outlined,
                size: 17,
                color: rec.isRecording ? AppColors.error : null,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Save snapshot (S)',
            visualDensity: VisualDensity.compact,
            onPressed: takingSnapshot ? null : onTakeSnapshot,
            icon: const Icon(Icons.photo_camera_outlined, size: 17),
          ),
          IconButton(
            tooltip: 'Reconnect stream (R)',
            visualDensity: VisualDensity.compact,
            onPressed: () => unawaited(rtsp.reconnect()),
            icon: const Icon(Icons.refresh, size: 17),
          ),
          IconButton(
            tooltip: 'Fullscreen (F11)',
            visualDensity: VisualDensity.compact,
            onPressed: onToggleFullScreen,
            icon: const Icon(Icons.fullscreen, size: 18),
          ),
          IconButton(
            tooltip: 'Edit camera',
            visualDensity: VisualDensity.compact,
            onPressed: onEditCamera,
            icon: const Icon(Icons.tune, size: 17),
          ),
        ],
      ),
    );
  }
}

class _MetaDivider extends StatelessWidget {
  const _MetaDivider();

  @override
  Widget build(BuildContext context) => Container(
    height: 14,
    width: 1,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFF2A333E),
  );
}
