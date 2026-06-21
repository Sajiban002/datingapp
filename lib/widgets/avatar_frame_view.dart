import 'dart:math' as math;

import 'package:dating_app/models/avatar_frame.dart';
import 'package:flutter/material.dart';

/// Аватар-«кружок» с декоративной рамкой.
///
/// Для анимированных PRO-рамок (огонь, сердцебиение, пульс, орбита, радуга)
/// внутри запускается лёгкий [AnimationController]. Чтобы карта не «тормозила»
/// от десятков анимаций, на чужих метках передавайте `animate: false` — тогда
/// рамка рисуется статичным «кадром», сохраняя свой стиль.
class AvatarFrameView extends StatefulWidget {
  const AvatarFrameView({
    super.key,
    required this.frameId,
    required this.size,
    this.imageUrl,
    this.initial,
    this.animate = true,
  });

  /// Ключ рамки (поле `avatarFrame` пользователя).
  final String frameId;

  /// Полный внешний диаметр виджета.
  final double size;

  final String? imageUrl;

  /// Буква-заглушка, когда фото нет.
  final String? initial;

  /// Анимировать ли рамку (если она анимированная).
  final bool animate;

  @override
  State<AvatarFrameView> createState() => _AvatarFrameViewState();
}

class _AvatarFrameViewState extends State<AvatarFrameView>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  late AvatarFrame _frame;

  @override
  void initState() {
    super.initState();
    _frame = AvatarFrame.byId(widget.frameId);
    _sync();
  }

  void _sync() {
    final needs = widget.animate && _frame.isAnimated;
    if (needs && _ctrl == null) {
      _ctrl = AnimationController(vsync: this, duration: _durationFor(_frame.kind))
        ..repeat();
    } else if (needs && _ctrl != null) {
      _ctrl!.duration = _durationFor(_frame.kind);
      if (!_ctrl!.isAnimating) _ctrl!.repeat();
    } else if (!needs && _ctrl != null) {
      _ctrl!.dispose();
      _ctrl = null;
    }
  }

  static Duration _durationFor(AvatarFrameKind kind) {
    switch (kind) {
      case AvatarFrameKind.fire:
        return const Duration(milliseconds: 1100);
      case AvatarFrameKind.heartbeat:
        return const Duration(milliseconds: 1200);
      case AvatarFrameKind.pulse:
        return const Duration(milliseconds: 2600);
      case AvatarFrameKind.orbit:
        return const Duration(milliseconds: 4200);
      case AvatarFrameKind.rotating:
      case AvatarFrameKind.rainbow:
        return const Duration(milliseconds: 5200);
      default:
        return const Duration(milliseconds: 2400);
    }
  }

  @override
  void didUpdateWidget(covariant AvatarFrameView old) {
    super.didUpdateWidget(old);
    if (old.frameId != widget.frameId || old.animate != widget.animate) {
      _frame = AvatarFrame.byId(widget.frameId);
      _sync();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final band = s * 0.12;
    final avatarD = s - band * 2;

    final frameLayer = _ctrl != null
        ? AnimatedBuilder(
            animation: _ctrl!,
            builder: (_, __) => CustomPaint(
              size: Size(s, s),
              painter: _FramePainter(frame: _frame, t: _ctrl!.value),
            ),
          )
        : CustomPaint(
            size: Size(s, s),
            painter: _FramePainter(frame: _frame, t: 0),
          );

    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: frameLayer),
          _AvatarCore(
            diameter: avatarD,
            imageUrl: widget.imageUrl,
            initial: widget.initial,
          ),
        ],
      ),
    );
  }
}

class _AvatarCore extends StatelessWidget {
  const _AvatarCore({
    required this.diameter,
    required this.imageUrl,
    required this.initial,
  });

  final double diameter;
  final String? imageUrl;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    final border = (diameter * 0.05).clamp(1.5, 4.0);
    final hasImg = imageUrl != null && imageUrl!.isNotEmpty;
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: border.toDouble()),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: hasImg
            ? Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() {
    final letter = (initial != null && initial!.isNotEmpty)
        ? initial![0].toUpperCase()
        : '?';
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF7A8E), Color(0xFFF54E5E)],
        ),
      ),
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            color: Colors.white,
            fontSize: diameter * 0.42,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

/// Рисует рамку выбранного типа. [t] — фаза анимации 0..1.
class _FramePainter extends CustomPainter {
  _FramePainter({required this.frame, required this.t});

  final AvatarFrame frame;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final band = size.width * 0.12;
    final avatarR = r - band; // радиус самого аватара
    final ringR = avatarR + band * 0.5; // центр кольца-рамки

    switch (frame.kind) {
      case AvatarFrameKind.none:
        _none(canvas, c, ringR, band);
        break;
      case AvatarFrameKind.solid:
        _solid(canvas, c, ringR, band);
        break;
      case AvatarFrameKind.gradientRing:
        _sweepRing(canvas, c, ringR, band, rotate: 0);
        break;
      case AvatarFrameKind.rotating:
        _sweepRing(canvas, c, ringR, band, rotate: t * 2 * math.pi);
        break;
      case AvatarFrameKind.rainbow:
        _rainbow(canvas, c, ringR, band);
        break;
      case AvatarFrameKind.fire:
        _fire(canvas, c, avatarR, band, size.width);
        break;
      case AvatarFrameKind.heartbeat:
        _heartbeat(canvas, c, avatarR, band);
        break;
      case AvatarFrameKind.pulse:
        _pulse(canvas, c, avatarR, band);
        break;
      case AvatarFrameKind.orbit:
        _orbit(canvas, c, ringR, band);
        break;
    }
  }

  Rect _rect(Offset c, double radius) =>
      Rect.fromCircle(center: c, radius: radius);

  void _none(Canvas canvas, Offset c, double ringR, double band) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band * 0.32
      ..color = frame.colors.first.withOpacity(0.85);
    canvas.drawCircle(c, ringR, p);
  }

  void _solid(Canvas canvas, Offset c, double ringR, double band) {
    final col = frame.colors;
    // Мягкий внешний ореол.
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.95
        ..color = col.first.withOpacity(0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.4),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band * 0.7
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: col.length >= 2 ? col : [col.first, col.first],
      ).createShader(_rect(c, ringR));
    canvas.drawCircle(c, ringR, ring);
  }

  void _sweepRing(Canvas canvas, Offset c, double ringR, double band,
      {required double rotate}) {
    final col = [...frame.colors, frame.colors.first];
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.9
        ..color = frame.colors.first.withOpacity(0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.45),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band * 0.72
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: col,
        transform: GradientRotation(rotate - math.pi / 2),
      ).createShader(_rect(c, ringR));
    canvas.drawCircle(c, ringR, ring);
  }

  void _rainbow(Canvas canvas, Offset c, double ringR, double band) {
    final col = [...frame.colors, frame.colors.first];
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 1.05
        ..color = Colors.white.withOpacity(0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.5),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band * 0.8
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: col,
        transform: GradientRotation(t * 2 * math.pi),
      ).createShader(_rect(c, ringR));
    canvas.drawCircle(c, ringR, ring);
  }

  void _fire(Canvas canvas, Offset c, double avatarR, double band, double s) {
    final base = avatarR + band * 0.18;
    // Тёплый ореол под языками пламени.
    canvas.drawCircle(
      c,
      base + band * 0.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 1.1
        ..color = const Color(0xFFFF6D00).withOpacity(0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.55),
    );

    final n = (s / 5).clamp(20, 34).toInt();
    final outer = frame.colors[1]; // оранжевый
    final tip = frame.colors[2]; // жёлтый
    final deep = frame.colors[0]; // красный
    for (var i = 0; i < n; i++) {
      final a = i / n * 2 * math.pi;
      // Органичное мерцание из двух волн с фазовым сдвигом по индексу.
      final f1 = 0.5 + 0.5 * math.sin(t * 2 * math.pi + i * 1.7);
      final f2 = 0.5 + 0.5 * math.sin(t * 2 * math.pi * 2.0 + i * 0.6);
      final flick = (0.45 + 0.75 * f1 * (0.5 + 0.5 * f2)).clamp(0.0, 1.4);
      final len = band * (0.55 + 1.05 * flick);
      final half = (2 * math.pi / n) * 0.55;
      // Внешний (красно-оранжевый) язык.
      canvas.drawPath(
        _flame(c, a, base, len, half),
        Paint()..color = Color.lerp(deep, outer, 0.55)!.withOpacity(0.95),
      );
      // Горячее жёлтое ядро покороче.
      canvas.drawPath(
        _flame(c, a, base, len * 0.62, half * 0.7),
        Paint()..color = Color.lerp(outer, tip, flick.clamp(0.0, 1.0))!,
      );
    }

    // Аккуратное кольцо у самого аватара, чтобы основание пламени читалось.
    canvas.drawCircle(
      c,
      base,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.34
        ..color = deep.withOpacity(0.9),
    );
  }

  Path _flame(Offset c, double a, double rIn, double len, double half) {
    Offset polar(double ang, double rad) =>
        c + Offset(math.cos(ang) * rad, math.sin(ang) * rad);
    final left = polar(a - half, rIn);
    final right = polar(a + half, rIn);
    final tip = polar(a, rIn + len);
    final cl = polar(a - half * 0.45, rIn + len * 0.5);
    final cr = polar(a + half * 0.45, rIn + len * 0.5);
    return Path()
      ..moveTo(left.dx, left.dy)
      ..quadraticBezierTo(cl.dx, cl.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(cr.dx, cr.dy, right.dx, right.dy)
      ..close();
  }

  void _heartbeat(Canvas canvas, Offset c, double avatarR, double band) {
    final e = _beat(t);
    final ringR = avatarR + band * 0.5 + e * band * 0.22;
    final col = frame.colors.first;
    // Пульсирующий ореол.
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * (0.7 + 0.7 * e)
        ..color = col.withOpacity(0.30 + 0.45 * e)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * (0.3 + 0.4 * e)),
    );
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.6
        ..shader = LinearGradient(
          colors: frame.colors.length >= 2
              ? frame.colors
              : [col, col],
        ).createShader(_rect(c, ringR)),
    );
    // Маленькое сердечко сверху, «бьётся» вместе с кольцом.
    final hs = band * (1.0 + 0.5 * e);
    final top = Offset(c.dx, c.dy - ringR);
    canvas.save();
    canvas.translate(top.dx, top.dy);
    canvas.drawPath(
      _heart(hs),
      Paint()..color = Colors.white.withOpacity(0.92),
    );
    canvas.restore();
  }

  double _beat(double x) {
    double bump(double centre, double width, double amp) =>
        amp * math.exp(-math.pow((x - centre) / width, 2).toDouble());
    final v = bump(0.10, 0.05, 1.0) + bump(0.28, 0.06, 0.65);
    return v.clamp(0.0, 1.0);
  }

  Path _heart(double s) {
    // s — примерная высота сердечка; центрируем относительно (0,0).
    final w = s, h = s;
    final p = Path();
    p.moveTo(0, h * 0.28);
    p.cubicTo(-w * 0.5, -h * 0.18, -w * 0.5, h * 0.42, 0, h * 0.72);
    p.cubicTo(w * 0.5, h * 0.42, w * 0.5, -h * 0.18, 0, h * 0.28);
    p.close();
    return p.shift(Offset(0, -h * 0.34));
  }

  void _pulse(Canvas canvas, Offset c, double avatarR, double band) {
    final baseR = avatarR + band * 0.45;
    final col = frame.colors;
    // Базовое кольцо.
    canvas.drawCircle(
      c,
      baseR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.55
        ..shader = LinearGradient(
          colors: col.length >= 2 ? col : [col.first, col.first],
        ).createShader(_rect(c, baseR)),
    );
    // Три расходящихся «сонара».
    const rings = 3;
    for (var k = 0; k < rings; k++) {
      final phase = (t + k / rings) % 1.0;
      final rr = baseR + phase * band * 1.5;
      final op = (1.0 - phase) * 0.6;
      canvas.drawCircle(
        c,
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = band * 0.28
          ..color = col.first.withOpacity(op.clamp(0.0, 1.0)),
      );
    }
  }

  void _orbit(Canvas canvas, Offset c, double ringR, double band) {
    final col = frame.colors;
    // Тонкое базовое кольцо.
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.34
        ..shader = SweepGradient(
          colors: [...col, col.first],
          transform: GradientRotation(t * 2 * math.pi),
        ).createShader(_rect(c, ringR)),
    );
    // Искры на орбите.
    const dots = 4;
    for (var k = 0; k < dots; k++) {
      final ang = t * 2 * math.pi + k * 2 * math.pi / dots;
      final pos = c + Offset(math.cos(ang) * ringR, math.sin(ang) * ringR);
      final color = Color.lerp(col.first, col.last, k / dots)!;
      canvas.drawCircle(
        pos,
        band * 0.7,
        Paint()
          ..color = color.withOpacity(0.55)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.5),
      );
      canvas.drawCircle(pos, band * 0.32, Paint()..color = Colors.white);
      canvas.drawCircle(
          pos, band * 0.2, Paint()..color = color.withOpacity(0.9));
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) =>
      old.t != t || old.frame.id != frame.id;
}
