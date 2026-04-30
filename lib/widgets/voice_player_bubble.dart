
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

class VoicePlayerBubble extends StatefulWidget {
  const VoicePlayerBubble({
    super.key,
    required this.url,
    required this.durationMs,
    this.foreground,
    this.accent,
  });

  final String url;
  final int durationMs;

  final Color? foreground;

  final Color? accent;

  @override
  State<VoicePlayerBubble> createState() => _VoicePlayerBubbleState();
}

class _VoicePlayerBubbleState extends State<VoicePlayerBubble> {
  final _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _duration = Duration(milliseconds: widget.durationMs);
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() => _playing = s == PlayerState.playing);
    });
    _posSub = _player.onPositionChanged.listen((p) {
      if (!mounted) return;
      setState(() => _position = p);
    });
    _durSub = _player.onDurationChanged.listen((d) {
      if (!mounted) return;
      if (d.inMilliseconds > 0) setState(() => _duration = d);
    });
    _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _position = Duration.zero;
      });
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _player.pause();
        return;
      }
      if (_position.inMilliseconds > 0 &&
          _position.inMilliseconds < _duration.inMilliseconds) {
        await _player.resume();
        return;
      }
      setState(() => _loading = true);
      await _player.play(UrlSource(widget.url));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не получилось воспроизвести: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _seekTo(double fraction) async {
    final ms = (_duration.inMilliseconds * fraction).round();
    await _player.seek(Duration(milliseconds: ms));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = widget.foreground ?? scheme.onSurface;
    final accent = widget.accent ?? scheme.primary;

    final total = _duration.inMilliseconds == 0 ? 1 : _duration.inMilliseconds;
    final progress = (_position.inMilliseconds / total).clamp(0.0, 1.0);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: accent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _loading ? null : _toggle,
              child: SizedBox(
                width: 36,
                height: 36,
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (ctx, cons) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) {
                        final dx = d.localPosition.dx.clamp(0.0, cons.maxWidth);
                        _seekTo(dx / cons.maxWidth);
                      },
                      onTapDown: (d) {
                        final dx = d.localPosition.dx.clamp(0.0, cons.maxWidth);
                        _seekTo(dx / cons.maxWidth);
                      },
                      child: SizedBox(
                        height: 22,
                        child: CustomPaint(
                          painter: _WaveformPainter(
                            progress: progress,
                            baseColor: fg.withOpacity(0.25),
                            activeColor: accent,
                          ),
                          size: Size(cons.maxWidth, 22),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text(
                  _fmt(_playing || _position.inMilliseconds > 0
                      ? _position
                      : _duration),
                  style: TextStyle(
                    fontSize: 11,
                    color: fg.withOpacity(0.6),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final m = two(d.inMinutes.remainder(60));
    final s = two(d.inSeconds.remainder(60));
    return '$m:$s';
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.progress,
    required this.baseColor,
    required this.activeColor,
  });

  final double progress;
  final Color baseColor;
  final Color activeColor;

  static const int _barCount = 32;
  static const List<double> _pattern = [
    0.35, 0.6, 0.45, 0.8, 0.55, 0.7, 0.3, 0.5,
    0.9, 0.4, 0.65, 0.35, 0.75, 0.5, 0.6, 0.85,
    0.4, 0.7, 0.5, 0.95, 0.45, 0.55, 0.3, 0.6,
    0.7, 0.35, 0.8, 0.45, 0.65, 0.4, 0.55, 0.3,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final barW = size.width / (_barCount * 1.6);
    final gap = barW * 0.6;
    final step = barW + gap;
    final activeWidth = size.width * progress;

    for (int i = 0; i < _barCount; i++) {
      final h = _pattern[i % _pattern.length] * size.height;
      final x = i * step;
      final y = (size.height - h) / 2;
      final paint = Paint()
        ..color = x + barW / 2 <= activeWidth ? activeColor : baseColor
        ..strokeCap = StrokeCap.round;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barW, h),
        Radius.circular(barW / 2),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.progress != progress ||
      old.baseColor != baseColor ||
      old.activeColor != activeColor;
}
