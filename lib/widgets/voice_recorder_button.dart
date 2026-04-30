
import 'dart:async';

import 'package:dating_app/services/voice_message_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef VoiceRecordedCallback = void Function(
    String filePath, Duration duration);

class VoiceRecorderButton extends StatefulWidget {
  const VoiceRecorderButton({
    super.key,
    required this.onRecorded,
    this.color,
    this.iconColor,
    this.onPermissionDenied,
    this.onError,
  });

  final VoiceRecordedCallback onRecorded;

  final Color? color;

  final Color? iconColor;

  final VoidCallback? onPermissionDenied;

  final void Function(Object error)? onError;

  @override
  State<VoiceRecorderButton> createState() => _VoiceRecorderButtonState();
}

class _VoiceRecorderButtonState extends State<VoiceRecorderButton> {
  final _service = VoiceMessageService();

  bool _recording = false;
  bool _willCancel = false;
  double _dx = 0;
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  OverlayEntry? _overlayEntry;

  static const double _cancelThreshold = 80;

  @override
  void dispose() {
    _timer?.cancel();
    _removeOverlay();
    _service.dispose();
    super.dispose();
  }

  void _showOverlay() {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _overlayEntry = OverlayEntry(
      builder: (ctx) => Positioned(
        left: 0,
        right: 0,
        bottom: MediaQuery.of(ctx).viewInsets.bottom + 70,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _RecordingBar(
              elapsed: _elapsed,
              willCancel: _willCancel,
              dx: _dx,
            ),
          ),
        ),
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  void _refreshOverlay() {
    _overlayEntry?.markNeedsBuild();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  Future<void> _start() async {
    try {
      await _service.start();
      HapticFeedback.mediumImpact();
      setState(() {
        _recording = true;
        _willCancel = false;
        _dx = 0;
        _elapsed = Duration.zero;
      });
      _showOverlay();
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => _elapsed = _service.currentDuration);
        _refreshOverlay();
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('микрофон')) {
        widget.onPermissionDenied?.call();
      } else {
        widget.onError?.call(e);
      }
    }
  }

  Future<void> _finish({required bool cancelled}) async {
    _timer?.cancel();
    _timer = null;
    _removeOverlay();
    if (!_recording) return;
    setState(() => _recording = false);
    try {
      if (cancelled) {
        await _service.cancel();
        HapticFeedback.selectionClick();
        return;
      }
      final result = await _service.stop();
      if (result == null) {
        return;
      }
      HapticFeedback.lightImpact();
      widget.onRecorded(result.filePath, result.duration);
    } catch (e) {
      widget.onError?.call(e);
    } finally {
      if (mounted) {
        setState(() {
          _willCancel = false;
          _dx = 0;
          _elapsed = Duration.zero;
        });
      }
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_recording) return;
    setState(() {
      _dx += d.delta.dx;
      if (_dx > 0) _dx = 0;
      _willCancel = _dx.abs() >= _cancelThreshold;
    });
    _refreshOverlay();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.color ?? Theme.of(context).colorScheme.primary;
    final fg = widget.iconColor ?? Colors.white;

    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: _recording ? 52 : 40,
      height: _recording ? 52 : 40,
      decoration: BoxDecoration(
        color: _willCancel ? Colors.red : bg,
        shape: BoxShape.circle,
        boxShadow: _recording
            ? [
                BoxShadow(
                  color: Colors.red.withOpacity(0.35),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Icon(
        _recording ? Icons.mic : Icons.mic_none_rounded,
        color: fg,
        size: _recording ? 24 : 20,
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (_) => _start(),
      onLongPressMoveUpdate: (d) {
        if (!_recording) return;
        setState(() {
          _dx = d.offsetFromOrigin.dx;
          if (_dx > 0) _dx = 0;
          _willCancel = _dx.abs() >= _cancelThreshold;
        });
        _refreshOverlay();
      },
      onLongPressEnd: (_) => _finish(cancelled: _willCancel),
      onLongPressCancel: () => _finish(cancelled: true),
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: (_) => _finish(cancelled: _willCancel),
      child: button,
    );
  }
}

class _RecordingBar extends StatelessWidget {
  const _RecordingBar({
    required this.elapsed,
    required this.willCancel,
    required this.dx,
  });

  final Duration elapsed;
  final bool willCancel;
  final double dx;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = willCancel ? Colors.red : scheme.onSurface;
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: willCancel
                ? Colors.red.withOpacity(0.5)
                : Colors.red.withOpacity(0.3),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            const _PulsingDot(),
            const SizedBox(width: 12),
            Text(
              _fmt(elapsed),
              style: TextStyle(
                fontFeatures: const [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 1,
              height: 18,
              color: scheme.onSurface.withOpacity(0.15),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Transform.translate(
                offset: Offset(dx.clamp(-40.0, 0.0), 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded,
                        size: 20, color: color.withOpacity(0.7)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        willCancel
                            ? 'Отпусти, чтобы отменить'
                            : 'Смахни влево, чтобы отменить',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: color.withOpacity(0.85),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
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

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 1))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        return SizedBox(
          width: 18,
          height: 18,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.18 * (1 - t)),
                  shape: BoxShape.circle,
                ),
              ),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.5 + 0.5 * t),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
