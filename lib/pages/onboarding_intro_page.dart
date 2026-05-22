import 'dart:math' as math;

import 'package:dating_app/pages/auth_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingIntroPage extends StatefulWidget {
  const OnboardingIntroPage({super.key});

  static const String _seenKey = 'onboarding_intro_seen_v2';

  static Future<bool> hasSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seenKey) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenKey, true);
  }

  @override
  State<OnboardingIntroPage> createState() => _OnboardingIntroPageState();
}

class _OnboardingIntroPageState extends State<OnboardingIntroPage> {
  final _controller = PageController();
  int _index = 0;

  static const List<_IntroSlide> _slides = [
    _IntroSlide(
      title: 'Найди свою искру',
      subtitle:
          'Реальные люди, живые знакомства и встречи, которые меняют всё. Свайпай — и зажигай.',
      icon: Icons.favorite_rounded,
      primary: Color(0xFFFF5A5F),
      secondary: Color(0xFFFF8FA3),
      accent: Color(0xFFFFD166),
    ),
    _IntroSlide(
      title: 'Общайся вживую',
      subtitle:
          'Чаты, голосовые и видеозвонки прямо в приложении. Без переходов, без лишних шагов.',
      icon: Icons.chat_bubble_rounded,
      primary: Color(0xFFFF5A5F),
      secondary: Color(0xFFFFB199),
      accent: Color(0xFF6C8CFF),
    ),
    _IntroSlide(
      title: 'Безопасность прежде всего',
      subtitle:
          'Верификация по фото и документу, модерация и приватность. Знакомься спокойно.',
      icon: Icons.verified_user_rounded,
      primary: Color(0xFFFF5A5F),
      secondary: Color(0xFFFF7AA2),
      accent: Color(0xFF2EE6A1),
    ),
  ];

  bool get _isLast => _index == _slides.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await OnboardingIntroPage.markSeen();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 360),
        pageBuilder: (_, __, ___) => const AuthWrapper(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  void _next() {
    if (_isLast) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];
    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              slide.primary,
              slide.secondary,
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BlobPainter(
                  accent: slide.accent,
                  primary: slide.primary,
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.35),
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.local_fire_department_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Spark',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: _finish,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          child: const Text(
                            'Пропустить',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _slides.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (_, i) => _SlideView(slide: _slides[i]),
                    ),
                  ),
                  _PageDots(count: _slides.length, current: _index),
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _next,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: slide.primary,
                          elevation: 0,
                          shadowColor: Colors.black26,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(_isLast ? 'Начать' : 'Далее'),
                            const SizedBox(width: 8),
                            Icon(
                              _isLast
                                  ? Icons.favorite_rounded
                                  : Icons.arrow_forward_rounded,
                              size: 20,
                              color: slide.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroSlide {
  const _IntroSlide({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.primary,
    required this.secondary,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color primary;
  final Color secondary;
  final Color accent;
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _IntroSlide slide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxHeight < 480;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _HeroArt(slide: slide, compact: isCompact),
                SizedBox(height: isCompact ? 24 : 36),
                Text(
                  slide.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 24 : 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.6,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  slide.subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 14 : 15,
                    height: 1.45,
                    color: Colors.white.withOpacity(0.92),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HeroArt extends StatelessWidget {
  const _HeroArt({required this.slide, this.compact = false});
  final _IntroSlide slide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final outer = compact ? 170.0 : 220.0;
    final mid = compact ? 124.0 : 160.0;
    final inner = compact ? 92.0 : 120.0;
    final box = compact ? 200.0 : 240.0;
    return SizedBox(
      height: box,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: outer,
            height: outer,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.10),
              border: Border.all(
                color: Colors.white.withOpacity(0.18),
                width: 1.5,
              ),
            ),
          ),
          Container(
            width: mid,
            height: mid,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.16),
              border: Border.all(
                color: Colors.white.withOpacity(0.28),
                width: 1.5,
              ),
            ),
          ),
          Positioned(
            top: compact ? 0 : 6,
            right: compact ? 18 : 24,
            child: _FloatingShape(
              size: compact ? 30 : 38,
              color: slide.accent,
              icon: Icons.favorite_rounded,
            ),
          ),
          Positioned(
            bottom: compact ? 10 : 18,
            left: compact ? 10 : 14,
            child: _FloatingShape(
              size: compact ? 24 : 30,
              color: Colors.white,
              icon: Icons.star_rounded,
              iconColor: slide.primary,
            ),
          ),
          Positioned(
            bottom: compact ? 24 : 36,
            right: compact ? 12 : 18,
            child: _FloatingShape(
              size: compact ? 18 : 22,
              color: slide.accent.withOpacity(0.85),
            ),
          ),
          Positioned(
            top: compact ? 40 : 50,
            left: compact ? 2 : 6,
            child: _FloatingShape(
              size: compact ? 14 : 18,
              color: Colors.white.withOpacity(0.85),
            ),
          ),
          Container(
            width: inner,
            height: inner,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.white, Colors.white.withOpacity(0.85)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Icon(
              slide.icon,
              size: compact ? 42 : 54,
              color: slide.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingShape extends StatelessWidget {
  const _FloatingShape({
    required this.size,
    required this.color,
    this.icon,
    this.iconColor,
  });

  final double size;
  final Color color;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: icon == null
          ? null
          : Icon(
              icon,
              size: size * 0.55,
              color: iconColor ?? Colors.white,
            ),
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter({required this.accent, required this.primary});

  final Color accent;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    final paintA = Paint()..color = accent.withOpacity(0.22);
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.18),
      size.width * 0.45,
      paintA,
    );

    final paintB = Paint()..color = Colors.white.withOpacity(0.10);
    canvas.drawCircle(
      Offset(-size.width * 0.15, size.height * 0.55),
      size.width * 0.55,
      paintB,
    );

    final paintC = Paint()..color = accent.withOpacity(0.16);
    canvas.drawCircle(
      Offset(size.width * 0.18, size.height * 0.95),
      size.width * 0.35,
      paintC,
    );

    final paintD = Paint()..color = Colors.white.withOpacity(0.07);
    final path = Path()
      ..moveTo(size.width * 0.5, size.height * 0.08)
      ..quadraticBezierTo(
        size.width * 0.9,
        size.height * 0.25,
        size.width * 0.78,
        size.height * 0.55,
      )
      ..quadraticBezierTo(
        size.width * 0.65,
        size.height * 0.85,
        size.width * 0.25,
        size.height * 0.7,
      )
      ..close();
    canvas.drawPath(path, paintD);

    final random = math.Random(42);
    final paintDot = Paint()..color = Colors.white.withOpacity(0.35);
    for (var i = 0; i < 18; i++) {
      final dx = random.nextDouble() * size.width;
      final dy = random.nextDouble() * size.height;
      final r = 1.0 + random.nextDouble() * 2.5;
      canvas.drawCircle(Offset(dx, dy), r, paintDot);
    }
  }

  @override
  bool shouldRepaint(covariant _BlobPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.primary != primary;
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});
  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          height: 8,
          width: active ? 28 : 8,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white.withOpacity(0.4),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
