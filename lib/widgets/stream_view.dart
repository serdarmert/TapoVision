import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../services/rtsp_service.dart';
import '../theme/colors.dart';

class StreamView extends StatefulWidget {
  final String rtspUrl;
  final VoidCallback? onDoubleTap;

  const StreamView({super.key, required this.rtspUrl, this.onDoubleTap});

  @override
  State<StreamView> createState() {
    return _StreamViewState();
  }
}

class _StreamViewState extends State<StreamView> {
  late final RtspService _rtspService;

  @override
  void initState() {
    super.initState();
    _rtspService = RtspService.instance;
    unawaited(_rtspService.open(widget.rtspUrl));
  }

  @override
  void didUpdateWidget(covariant StreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rtspUrl != widget.rtspUrl) {
      unawaited(_rtspService.open(widget.rtspUrl));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTap: widget.onDoubleTap,
              child: Video(controller: _rtspService.videoController),
            ),
            ValueListenableBuilder<StreamState>(
              valueListenable: _rtspService.stateListenable,
              builder: (context, streamState, _) {
                return switch (streamState.status) {
                  StreamStatus.connecting => const _StreamOverlay(
                    message: 'Connecting to camera…',
                    showSpinner: true,
                  ),
                  StreamStatus.buffering => const _StreamOverlay(
                    message: 'Buffering stream…',
                    showSpinner: true,
                    dimBackground: false,
                  ),
                  StreamStatus.reconnecting => const _StreamOverlay(
                    message: 'Reconnecting to camera…',
                    showSpinner: true,
                  ),
                  StreamStatus.error => _StreamOverlay(
                    message:
                        streamState.errorMessage ??
                        'Unable to connect to camera stream.',
                    isError: true,
                    onRetry: () => unawaited(_rtspService.reconnect()),
                  ),
                  StreamStatus.playing ||
                  StreamStatus.idle => const SizedBox.shrink(),
                };
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StreamOverlay extends StatelessWidget {
  const _StreamOverlay({
    required this.message,
    this.showSpinner = false,
    this.isError = false,
    this.dimBackground = true,
    this.onRetry,
  });

  final String message;
  final bool showSpinner;
  final bool isError;
  final bool dimBackground;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: onRetry == null,
      child: Container(
        color: dimBackground
            ? Colors.black.withValues(alpha: 0.58)
            : Colors.transparent,
        alignment: Alignment.center,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isError
                  ? AppColors.error.withValues(alpha: 0.45)
                  : const Color(0xFF24303C),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showSpinner) ...[
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 12),
              ] else if (isError) ...[
                const Icon(
                  Icons.videocam_off_outlined,
                  color: AppColors.error,
                  size: 26,
                ),
                const SizedBox(height: 10),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
