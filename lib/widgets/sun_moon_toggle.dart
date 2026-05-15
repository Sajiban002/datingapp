
import 'dart:math' as math;

import 'package:dating_app/theme/theme_reveal_scope.dart';
import 'package:flutter/material.dart';

class SunMoonToggle extends StatefulWidget {
  const SunMoonToggle({
    super.key,
    required this.isDark,
    required this.onChanged,
    this.size = SunMoonToggleSize.normal,
  });

  final bool isDark;
  final ValueChanged<bool> onChanged;
  final SunMoonToggleSize size;

  @override
  State<SunMoonToggle> createState() => _SunMoonToggleState();
}

class _SunMoonToggleState extends State<SunMoonToggle> {
  final GlobalKey _knobKey = GlobalKey();

  Offset _findOrigin() {
    final box = _knobKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) {
      final size = MediaQuery.maybeOf(context)?.size;
      return size == null
          ? Offset.zero
          : Offset(size.width / 2, size.height / 2);
    }
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  Future<void> _handleTap() async {
    final next = !widget.isDark;
    final scope = ThemeRevealScope.maybeOf(context);
    if (scope == null) {
      widget.onChanged(next);
      return;
    }
    await scope.switchTheme(_findOrigin(), () => widget.onChanged(next));
  }

  @override
  Widget build(BuildContext context) {
    final m = _metrics(widget.size);
    final isDark = widget.isDark;

    final bgColor = Color.lerp(
      const Color(0xFFC8E6FF),
      const Color(0xFF111426),
      isDark ? 1.0 : 0.0,
    )!;

    return Semantics(
      button: true,
      toggled: isDark,
      label: isDark ? 'Светлая тема' : 'Тёмная тема',
      child: GestureDetector(
        key: _knobKey,
        onTap: _handleTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          width: m.width,
          height: m.height,
          padding: EdgeInsets.symmetric(horizontal: m.padding),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(m.height),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.30 : 0.10),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 280),
                  opacity: isDark ? 1.0 : 0.0,
                  child: const _Stars(),
                ),
              ),
              Positioned.fill(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 280),
                  opacity: isDark ? 0.0 : 1.0,
                  child: _Clouds(color: Colors.white.withOpacity(0.7)),
                ),
              ),
              AnimatedAlign(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                alignment:
                    isDark ? Alignment.centerRight : Alignment.centerLeft,
                child: _Knob(size: m.knob, isDark: isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _ToggleMetrics _metrics(SunMoonToggleSize size) {
    switch (size) {
      case SunMoonToggleSize.small:
        return const _ToggleMetrics(width: 52, height: 28, knob: 22, padding: 3);
      case SunMoonToggleSize.normal:
        return const _ToggleMetrics(width: 64, height: 34, knob: 26, padding: 4);
      case SunMoonToggleSize.large:
        return const _ToggleMetrics(width: 80, height: 42, knob: 34, padding: 4);
    }
  }
}

enum SunMoonToggleSize { small, normal, large }

class _ToggleMetrics {
  const _ToggleMetrics({
    required this.width,
    required this.height,
    required this.knob,
    required this.padding,
  });
  final double width;
  final double height;
  final double knob;
  final double padding;
}

class _Knob extends StatelessWidget {
  const _Knob({required this.size, required this.isDark});

  final double size;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isDark
            ? const RadialGradient(
                center: Alignment(-0.2, -0.2),
                radius: 0.9,
                colors: [Color(0xFFF6F1E0), Color(0xFFCFC7AE)],
              )
            : const RadialGradient(
                center: Alignment(-0.3, -0.3),
                radius: 0.95,
                colors: [Color(0xFFFFE680), Color(0xFFFFB347)],
              ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? const Color(0xFFE9DEB5) : const Color(0xFFFFB347))
                .withOpacity(0.55),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: child),
        child: isDark
            ? _MoonCraters(key: const ValueKey('moon'), size: size)
            : SizedBox(key: const ValueKey('sun'), width: size, height: size),
      ),
    );
  }
}

class _MoonCraters extends StatelessWidget {
  const _MoonCraters({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Color(0xFF8C8470).withOpacity(0.45);
    return Stack(
      children: [
        Positioned(
          left: size * 0.18,
          top: size * 0.22,
          child: _crater(size * 0.16, c),
        ),
        Positioned(
          right: size * 0.20,
          top: size * 0.42,
          child: _crater(size * 0.22, c),
        ),
        Positioned(
          left: size * 0.40,
          bottom: size * 0.16,
          child: _crater(size * 0.14, c),
        ),
      ],
    );
  }

  Widget _crater(double s, Color c) {
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _StarsPainter());
  }
}

class _StarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    final rng = math.Random(7);
    for (int i = 0; i < 7; i++) {
      final dx = rng.nextDouble() * size.width;
      final dy = rng.nextDouble() * size.height;
      final r = 0.6 + rng.nextDouble() * 1.0;
      paint.color = Colors.white.withOpacity(0.55 + rng.nextDouble() * 0.4);
      canvas.drawCircle(Offset(dx, dy), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StarsPainter oldDelegate) => false;
}

class _Clouds extends StatelessWidget {
  const _Clouds({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _CloudsPainter(color));
  }
}

class _CloudsPainter extends CustomPainter {
  _CloudsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final p = Path();
    final cy = size.height * 0.55;
    final cx = size.width * 0.72;
    p.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: 4));
    p.addOval(Rect.fromCircle(center: Offset(cx + 6, cy - 2), radius: 5));
    p.addOval(Rect.fromCircle(center: Offset(cx + 12, cy), radius: 3.5));
    canvas.drawPath(p, paint);
  }

  @override
  bool shouldRepaint(covariant _CloudsPainter oldDelegate) =>
      oldDelegate.color != color;
}
