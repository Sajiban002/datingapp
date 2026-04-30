
import 'package:dating_app/pages/auth_wrapper.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingIntroPage extends StatefulWidget {
  const OnboardingIntroPage({super.key});

  static const String _seenKey = 'onboarding_intro_seen_v1';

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
      icon: Icons.favorite_rounded,
      accent: AppColors.brand,
      accentSoft: AppColors.brandSoft,
      title: 'Добро пожаловать в Spark',
      subtitle:
          'Место, где реальные люди знакомятся, общаются и находят близких по духу.',
    ),
    _IntroSlide(
      icon: Icons.swipe_rounded,
      accent: AppColors.info,
      accentSoft: Color(0xFFE7F1FC),
      title: 'Свайп — и вы на связи',
      subtitle:
          'Смотрите анкеты, отмечайте интересных и начинайте разговор в один клик.',
    ),
    _IntroSlide(
      icon: Icons.verified_user_rounded,
      accent: AppColors.success,
      accentSoft: Color(0xFFE6F6EE),
      title: 'Безопасность — прежде всего',
      subtitle:
          'Верификация, настройки приватности и контроль — чтобы вам было спокойно.',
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
      MaterialPageRoute(builder: (_) => const AuthWrapper()),
    );
  }

  void _next() {
    if (_isLast) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _finish,
                    child: Text(
                      'Пропустить',
                      style: TextStyle(
                        color: secondary,
                        fontSize: 14,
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
            const SizedBox(height: 8),
            _PageDots(count: _slides.length, current: _index),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _next,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(_isLast ? 'Продолжить' : 'Далее'),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _IntroSlide {
  const _IntroSlide({
    required this.icon,
    required this.accent,
    required this.accentSoft,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final Color accentSoft;
  final String title;
  final String subtitle;
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _IntroSlide slide;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _FloatingArt(
            icon: slide.icon,
            accent: slide.accent,
            accentSoft: slide.accentSoft,
          ),
          const SizedBox(height: 40),
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            slide.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingArt extends StatelessWidget {
  const _FloatingArt({
    required this.icon,
    required this.accent,
    required this.accentSoft,
  });

  final IconData icon;
  final Color accent;
  final Color accentSoft;

  @override
  Widget build(BuildContext context) {
    final altSurface = Theme.of(context).colorScheme.surfaceContainerHighest;
    return SizedBox(
      height: 260,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 10,
            left: 20,
            child: _Bubble(size: 46, color: accentSoft),
          ),
          Positioned(
            top: 60,
            right: 10,
            child: _Bubble(size: 28, color: altSurface),
          ),
          Positioned(
            bottom: 30,
            left: 30,
            child: _Bubble(size: 22, color: altSurface),
          ),
          Positioned(
            bottom: 10,
            right: 30,
            child: _Bubble(size: 38, color: accentSoft),
          ),
          Container(
            width: 160,
            height: 160,
            decoration: BoxDecoration(
              color: accentSoft,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accent.withOpacity(0.15),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Icon(icon, size: 72, color: accent),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});
  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          height: 6,
          width: active ? 20 : 6,
          decoration: BoxDecoration(
            color: active ? scheme.primary : dividerColor,
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }
}
