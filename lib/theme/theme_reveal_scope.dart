
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class ThemeRevealScope extends StatefulWidget {
  const ThemeRevealScope({super.key, required this.child});

  final Widget child;

  static ThemeRevealScopeState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<ThemeRevealScopeState>();
  }

  @override
  State<ThemeRevealScope> createState() => ThemeRevealScopeState();
}

class ThemeRevealScopeState extends State<ThemeRevealScope>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _disposeSnapshot();
        _controller.reset();
      }
    });

  ui.Image? _snapshot;
  Offset _origin = Offset.zero;
  double _maxRadius = 0;
  bool _busy = false;

  void _disposeSnapshot() {
    _snapshot?.dispose();
    if (mounted) {
      setState(() => _snapshot = null);
    } else {
      _snapshot = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  Future<void> switchTheme(
    Offset origin,
    VoidCallback applyTheme,
  ) async {
    if (_busy) {
      applyTheme();
      return;
    }
    _busy = true;

    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        applyTheme();
        return;
      }

      final mq = MediaQuery.maybeOf(context);
      final dpr = mq?.devicePixelRatio ?? 1.0;
      final size = mq?.size ?? boundary.size;

      final ui.Image image;
      try {
        image = await boundary.toImage(pixelRatio: dpr);
      } catch (_) {
        applyTheme();
        return;
      }

      if (!mounted) {
        image.dispose();
        return;
      }

      final dx = math.max(origin.dx, size.width - origin.dx);
      final dy = math.max(origin.dy, size.height - origin.dy);
      final maxR = math.sqrt(dx * dx + dy * dy) + 24;

      setState(() {
        _snapshot?.dispose();
        _snapshot = image;
        _origin = origin;
        _maxRadius = maxR;
      });

      applyTheme();

      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      await _controller.forward(from: 0);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (_snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = Curves.easeInOutCubic.transform(_controller.value);
                    return CustomPaint(
                      painter: _ThemeRevealPainter(
                        snapshot: _snapshot!,
                        origin: _origin,
                        radius: _maxRadius * t,
                      ),
                      size: Size.infinite,
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ThemeRevealPainter extends CustomPainter {
  _ThemeRevealPainter({
    required this.snapshot,
    required this.origin,
    required this.radius,
  });

  final ui.Image snapshot;
  final Offset origin;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final cutout = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: origin, radius: radius))
      ..fillType = PathFillType.evenOdd;

    canvas.save();
    canvas.clipPath(cutout);
    paintImage(
      canvas: canvas,
      rect: Offset.zero & size,
      image: snapshot,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
    );
    canvas.restore();

    if (radius > 1) {
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withOpacity(0.18);
      canvas.drawCircle(origin, radius, edge);
    }
  }

  @override
  bool shouldRepaint(_ThemeRevealPainter old) =>
      old.radius != radius ||
      old.origin != origin ||
      old.snapshot != snapshot;
}
