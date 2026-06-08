
import 'package:appinio_swiper/appinio_swiper.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/widgets/profile_card.dart';
import 'package:dating_app/widgets/sun_moon_toggle.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum GenderFilter { all, male, female }

extension GenderFilterX on GenderFilter {
  String? get firestoreValue {
    switch (this) {
      case GenderFilter.all:
        return null;
      case GenderFilter.male:
        return 'male';
      case GenderFilter.female:
        return 'female';
    }
  }
}

const _kPrimary = Color(0xFFF54E5E);

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  AppinioSwiperController _swiperController = AppinioSwiperController();

  GenderFilter _gender = GenderFilter.all;

  List<UserModel> _users = [];
  final Set<String> _recordedSwipes = <String>{};

  bool _isLoading = true;
  bool _verifiedOnly = false;
  UserModel? _me;

  int _swiperGeneration = 0;

  // Живое смещение верхней карточки (для штампов ЛАЙК/НЕТ).
  final ValueNotifier<Offset> _dragNotifier = ValueNotifier(Offset.zero);

  // ВАЖНО: лента НЕ перестраивается через setState во время/после свайпа —
  // иначе AppinioSwiper сбивает внутренний индекс (был баг «пропуск каждого
  // второго»). Поэтому свайп не вызывает setState вообще.

  @override
  void initState() {
    super.initState();
    _loadMeAndUsers();
  }

  @override
  void dispose() {
    _swiperController.dispose();
    _dragNotifier.dispose();
    super.dispose();
  }

  void _resetSwiper() {
    _swiperController.dispose();
    _swiperController = AppinioSwiperController();
    _swiperGeneration++;
    _recordedSwipes.clear();
    _dragNotifier.value = Offset.zero;
  }

  List<UserModel> _getFakeUsers() => [
        UserModel(
          uid: 'fake1',
          name: 'Алиса',
          age: 24,
          isProfileComplete: true,
          avatarUrl: 'assets/images/avatar1.jpg',
          city: 'Алматы',
        ),
        UserModel(
          uid: 'fake2',
          name: 'Максим',
          age: 28,
          isProfileComplete: true,
          avatarUrl: 'assets/images/avatar2.jpg',
          city: 'Астана',
        ),
        UserModel(
          uid: 'fake3',
          name: 'Диана',
          age: 22,
          isProfileComplete: true,
          avatarUrl: 'assets/images/avatar3.jpg',
          city: 'Шымкент',
        ),
      ];

  Future<void> _loadMeAndUsers() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      _me = await _firestoreService.getUserProfile(uid);
    }
    await _loadUsers();
  }

  Future<void> _loadUsers() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _users = [];
    });

    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) {
      if (!mounted) return;
      setState(() {
        _users = _getFakeUsers();
        _isLoading = false;
      });
      return;
    }

    final users = await _firestoreService.getProfilesForSwipe(
      currentUserId,
      verifiedOnly: _verifiedOnly,
      gender: _gender.firestoreValue,
      me: _me,
    );
    if (!mounted) return;
    _resetSwiper();
    setState(() {
      _users = users;
      _isLoading = false;
    });
  }

  void _toggleVerifiedOnly() {
    if (_me?.hasVerificationBadge != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(
            'Фильтр доступен только верифицированным пользователям.'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.black87,
      ));
      return;
    }
    setState(() => _verifiedOnly = !_verifiedOnly);
    _loadUsers();
  }

  void _onSwipe(
      int previousIndex, int targetIndex, SwiperActivity activity) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;
    if (previousIndex < 0 || previousIndex >= _users.length) return;
    if (activity is! Swipe) return;

    _dragNotifier.value = Offset.zero;

    final swipedUser = _users[previousIndex];
    if (swipedUser.uid.startsWith('fake')) return;
    if (!_recordedSwipes.add(swipedUser.uid)) return;

    final isLiked = activity.direction == AxisDirection.right;

    // Никакого setState — иначе перестроится лента и собьётся индекс свайпа.
    if (isLiked) {
      _firestoreService.sendLikeRequest(currentUser.uid, swipedUser.uid);
    }

    _firestoreService.recordSwipe(
        currentUser.uid, swipedUser.uid, isLiked);
  }

  Future<void> _openFilterSheet() async {
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            Widget genderTile(
                GenderFilter v, IconData ic, String label) {
              final active = _gender == v;
              return ListTile(
                leading:
                    Icon(ic, color: active ? _kPrimary : scheme.onSurface),
                title: Text(label,
                    style: TextStyle(
                        fontWeight: active
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color:
                            active ? _kPrimary : scheme.onSurface)),
                trailing: active
                    ? Icon(Icons.check_rounded, color: _kPrimary)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  if (v != _gender) {
                    setState(() => _gender = v);
                    _loadUsers();
                  }
                },
              );
            }

            final canFilter = _me?.hasVerificationBadge == true;

            return SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 12),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(children: [
                    Text('Фильтры',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface)),
                  ]),
                ),
                const SizedBox(height: 4),
                
                ListTile(
                  leading: Icon(
                    _verifiedOnly
                        ? Icons.verified_rounded
                        : Icons.verified_outlined,
                    color: canFilter
                        ? (_verifiedOnly
                            ? AppColors.success
                            : scheme.onSurface)
                        : scheme.onSurface.withOpacity(0.3),
                  ),
                  title: Text('Только верифицированные',
                      style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: canFilter
                              ? scheme.onSurface
                              : scheme.onSurface.withOpacity(0.4))),
                  trailing: Switch.adaptive(
                    value: _verifiedOnly,
                    activeColor: AppColors.success,
                    onChanged: canFilter
                        ? (v) {
                            Navigator.pop(ctx);
                            _toggleVerifiedOnly();
                          }
                        : null,
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Кого показывать',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface.withOpacity(0.5))),
                  ),
                ),
                genderTile(GenderFilter.all, Icons.wc_rounded, 'Все'),
                genderTile(
                    GenderFilter.male, Icons.male_rounded, 'Парни'),
                genderTile(GenderFilter.female, Icons.female_rounded,
                    'Девушки'),
                const SizedBox(height: 12),
              ]),
            );
          },
        );
      },
    );
  }

  
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(child: _buildBody()),
            if (_users.isNotEmpty && !_isLoading) _buildButtons(),
          ],
        ),
      ),
    );
  }

  
  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          
          ListenableBuilder(
            listenable: themeController,
            builder: (_, __) => SunMoonToggle(
              isDark: themeController.isDark,
              onChanged: (_) => themeController.toggle(),
            ),
          ),

          
          const Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.local_fire_department_rounded,
                    color: _kPrimary, size: 24),
                SizedBox(width: 5),
                Text(
                  'Spark',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: _kPrimary,
                  ),
                ),
              ],
            ),
          ),

          
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _kPrimary),
            tooltip: 'Обновить ленту',
            onPressed: _loadUsers,
          ),
          _FilterIconButton(
            active: _verifiedOnly ||
                _gender != GenderFilter.all,
            onTap: _openFilterSheet,
          ),
        ],
      ),
    );
  }

  
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_users.isEmpty) {
      return _buildEmpty();
    }


    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Stack(
        children: [
          AppinioSwiper(
            key: ValueKey(_swiperGeneration),
            controller: _swiperController,
            cardCount: _users.length,
            loop: false,
            // Плавность: чуть больше угол, мягкая длинная анимация,
            // выше порог срабатывания — карта едет естественнее.
            maxAngle: 18,
            threshold: 70,
            duration: const Duration(milliseconds: 350),
            // Стопка карт сзади — ощущение глубины.
            backgroundCardCount: 2,
            backgroundCardScale: 0.94,
            backgroundCardOffset: const Offset(0, 24),
            onCardPositionChanged: (pos) =>
                _dragNotifier.value = pos.offset,
            onSwipeEnd: _onSwipe,
            onSwipeCancelled: (_) => _dragNotifier.value = Offset.zero,
            cardBuilder: (context, index) {
              if (index < 0 || index >= _users.length) {
                return const SizedBox.shrink();
              }
              final user = _users[index];
              final isFakeUser = user.uid.startsWith('fake');

              return ProfileCard(
                key: ValueKey('pc-${user.uid}'),
                user: user,
                isLocalImage: isFakeUser,
              );
            },
          ),
          // Фидбек свайпа: лёгкий оттенок экрана + всплывающие сердечки.
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<Offset>(
                valueListenable: _dragNotifier,
                builder: (_, drag, __) {
                  final dx = drag.dx;
                  final like = (dx / 90).clamp(0.0, 1.0);
                  final nope = (-dx / 90).clamp(0.0, 1.0);
                  return _SwipeFeedback(like: like, nope: nope);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(CupertinoIcons.heart_slash,
                  size: 32, color: scheme.primary),
            ),
            const SizedBox(height: 20),
            Text(
              _verifiedOnly ? 'Нет верифицированных' : 'Анкеты закончились',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3),
            ),
            const SizedBox(height: 8),
            Text(
              'Вернитесь позже или измените фильтры.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withOpacity(0.5),
                  height: 1.5),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _loadUsers,
              style: FilledButton.styleFrom(
                backgroundColor: _kPrimary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 12),
              ),
              child: const Text('Обновить',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildButtons() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _ActionButton(
            icon: Icons.close_rounded,
            color: const Color(0xFF747D8C),
            size: 62,
            iconSize: 29,
            onTap: () => _swiperController.swipeLeft(),
          ),
          const SizedBox(width: 36),
          _ActionButton(
            icon: Icons.favorite_rounded,
            color: _kPrimary,
            size: 72,
            iconSize: 32,
            onTap: () => _swiperController.swipeRight(),
            elevated: true,
          ),
        ],
      ),
    );
  }
}

/// Визуальный фидбек свайпа: плавный оттенок экрана и всплывающие сердечки
/// при лайке, мягкий серо-красный оттенок при отказе. Без текстовых штампов.
class _SwipeFeedback extends StatelessWidget {
  const _SwipeFeedback({required this.like, required this.nope});

  final double like; // 0..1 — свайп вправо
  final double nope; // 0..1 — свайп влево

  static const _likeColor = Color(0xFF2EE6A1);
  static const _nopeColor = Color(0xFFF54E5E);

  @override
  Widget build(BuildContext context) {
    final intensity = like > nope ? like : nope;
    if (intensity <= 0.001) return const SizedBox.shrink();
    final color = like >= nope ? _likeColor : _nopeColor;

    return Stack(
      children: [
        // Плавная заливка фона — экран слегка меняет цвет.
        Opacity(
          opacity: intensity * 0.16,
          child: Container(color: color),
        ),
        // Всплывающие сердечки при лайке.
        if (like > 0.02) ..._hearts(like),
        // Крупная иконка по центру как мягкий «водяной знак».
        Center(
          child: Opacity(
            opacity: intensity * 0.85,
            child: Icon(
              like >= nope
                  ? Icons.favorite_rounded
                  : Icons.close_rounded,
              size: 84 + 36 * intensity,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _hearts(double t) {
    // Несколько сердечек в фиксированных точках, поднимаются и проявляются.
    const spots = [
      [0.18, 0.72],
      [0.50, 0.82],
      [0.82, 0.70],
      [0.32, 0.55],
      [0.68, 0.58],
    ];
    return [
      for (var i = 0; i < spots.length; i++)
        Align(
          alignment: Alignment(spots[i][0] * 2 - 1,
              (spots[i][1] - t * 0.12) * 2 - 1),
          child: Opacity(
            opacity: (t * (1.0 - i * 0.12)).clamp(0.0, 1.0),
            child: Icon(
              Icons.favorite_rounded,
              size: 18 + 16 * t + i * 4,
              color: _likeColor.withOpacity(0.9),
            ),
          ),
        ),
    ];
  }
}

class _FilterIconButton extends StatelessWidget {
  const _FilterIconButton({required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active
              ? _kPrimary.withOpacity(0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.tune_rounded,
              size: 22,
              color: active
                  ? _kPrimary
                  : Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withOpacity(0.6),
            ),
            if (active)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: _kPrimary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.size,
    required this.iconSize,
    required this.onTap,
    this.elevated = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final VoidCallback? onTap;
  final bool elevated;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1E1E2E) : Colors.white;
    final enabled = widget.onTap != null;
    final color = enabled ? widget.color : widget.color.withOpacity(0.3);

    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          elevation: widget.elevated ? 8 : 4,
          shadowColor: widget.elevated
              ? color.withOpacity(0.4)
              : Colors.black.withOpacity(0.15),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Center(
              child: Icon(widget.icon, color: color, size: widget.iconSize),
            ),
          ),
        ),
      ),
    );
  }
}
