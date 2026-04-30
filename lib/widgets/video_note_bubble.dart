
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class VideoNoteBubble extends StatefulWidget {
  const VideoNoteBubble({
    super.key,
    required this.url,
    this.thumbUrl,
    this.durationMs,
    this.size = 184,
    this.isMine = false,
  });

  final String url;
  final String? thumbUrl;
  final int? durationMs;
  final double size;
  final bool isMine;

  @override
  State<VideoNoteBubble> createState() => _VideoNoteBubbleState();
}

class _VideoNoteBubbleState extends State<VideoNoteBubble> {
  VideoPlayerController? _controller;
  bool _initializing = false;
  bool _muted = true;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _ensureController() async {
    if (_controller != null || _initializing) return;
    _initializing = true;
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize();
      await c.setVolume(_muted ? 0.0 : 1.0);
      c.addListener(_onTick);
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _controller = c;
        _initializing = false;
      });
    } catch (_) {
      _initializing = false;
      if (mounted) setState(() {});
    }
  }

  void _onTick() {
    final c = _controller;
    if (c == null) return;
    if (mounted) setState(() {});
    if (c.value.position >= c.value.duration && c.value.duration > Duration.zero) {
      c.pause();
      c.seekTo(Duration.zero);
    }
  }

  Future<void> _togglePlay() async {
    await _ensureController();
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      if (c.value.position >= c.value.duration) {
        await c.seekTo(Duration.zero);
      }
      await c.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleMute() async {
    final c = _controller;
    setState(() => _muted = !_muted);
    if (c != null) {
      await c.setVolume(_muted ? 0.0 : 1.0);
    }
  }

  String _formatDuration(Duration d) {
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final isPlaying = c?.value.isPlaying ?? false;
    final position = c?.value.position ?? Duration.zero;
    final total = c?.value.duration ??
        Duration(milliseconds: widget.durationMs ?? 0);
    final progress = total.inMilliseconds == 0
        ? 0.0
        : (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

    return GestureDetector(
      onTap: _togglePlay,
      onDoubleTap: _toggleMute,
      child: AspectRatio(
        aspectRatio: 1.0,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RingPainter(
                    progress: progress,
                    trackColor: Colors.white.withOpacity(0.18),
                    fillColor: widget.isMine
                        ? Colors.white
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: ClipOval(
                    child: SizedBox.expand(
                      child: ColoredBox(
                        color: Colors.black,
                        child: c != null && c.value.isInitialized
                            ? FittedBox(
                                fit: BoxFit.cover,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox(
                                  width: c.value.size.width,
                                  height: c.value.size.height,
                                  child: VideoPlayer(c),
                                ),
                              )
                            : _buildThumb(),
                      ),
                    ),
                  ),
                ),
              ),
            if (!isPlaying)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 28),
              ),
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  c != null && c.value.isInitialized
                      ? _formatDuration(
                          isPlaying ? position : (total - position))
                      : _formatDuration(
                          Duration(milliseconds: widget.durationMs ?? 0)),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: GestureDetector(
                onTap: _toggleMute,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildThumb() {
    final thumb = widget.thumbUrl;
    if (thumb != null && thumb.isNotEmpty) {
      return Image.network(
        thumb,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return const Center(
      child: Icon(Icons.videocam_rounded, color: Colors.white54, size: 32),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
  });

  final double progress;
  final Color trackColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 2;

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;
    final fill = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const start = -math.pi / 2;
    canvas.drawArc(rect, start, 2 * math.pi * progress, false, fill);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.fillColor != fillColor;
}
