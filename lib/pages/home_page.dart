
import 'package:appinio_swiper/appinio_swiper.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/verification_page.dart';
import 'package:dating_app/pages/mapbox_map_page.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/utils/geo_utils.dart';
import 'package:dating_app/widgets/profile_card.dart';
import 'package:dating_app/widgets/sun_moon_toggle.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum HomeMode { friends, nearby }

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
  final LocationService _locationService = LocationService();
  AppinioSwiperController _swiperController = AppinioSwiperController();

  HomeMode _mode = HomeMode.friends;
  GenderFilter _gender = GenderFilter.all;
  double _radiusKm = 5.0;

  List<UserModel> _users = [];
  final Map<String, double> _distanceByUid = {};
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
      _distanceByUid.clear();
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

    if (_mode == HomeMode.friends) {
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
    } else {
      final me = _me;
      if (me == null || !me.hasVerificationBadge) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        return;
      }
      if (me.showNearby != true) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        return;
      }

      double? myLat;
      double? myLng;
      try {
        final loc = await _locationService.getCurrentLocation();
        if (loc != null) {
          myLat = loc.latitude;
          myLng = loc.longitude;
          await _firestoreService.setNearbyOptIn(
            uid: currentUserId,
            optIn: true,
            latitude: myLat,
            longitude: myLng,
            city: loc.city,
          );
        }
      } catch (_) {}

      if (myLat == null || myLng == null) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        return;
      }

      final searchRadius = _radiusKm.clamp(2.0, 10.0);
      final nearby = await _firestoreService.getNearbyProfiles(
        currentUserId,
        myLat: myLat,
        myLng: myLng,
        radiusKm: searchRadius,
        gender: _gender.firestoreValue,
      );

      if (!mounted) return;
      _resetSwiper();
      setState(() {
        _users = nearby.map((e) => e.user).toList();
        for (final n in nearby) {
          _distanceByUid[n.user.uid] = n.distanceKm;
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _enableNearby() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final agreed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        title: const Text('Включить поиск рядом?'),
        content: const Text(
          'Приложение будет использовать геолокацию для поиска людей '
          'неподалёку. Точный адрес никому не показывается.\n\n'
          'Отключить можно в любой момент.',
          style: TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Включить')),
        ],
      ),
    );
    if (agreed != true) return;

    final loc = await _locationService.getCurrentLocation();
    if (loc == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось получить локацию')));
      }
      return;
    }

    await _firestoreService.setNearbyOptIn(
      uid: uid,
      optIn: true,
      latitude: loc.latitude,
      longitude: loc.longitude,
      city: loc.city,
    );

    _me = await _firestoreService.getUserProfile(uid);
    await _loadUsers();
  }

  Future<void> _disableNearby() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await _firestoreService.setNearbyOptIn(uid: uid, optIn: false);
    _me = await _firestoreService.getUserProfile(uid);
    if (!mounted) return;
    setState(() {});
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

            final canFilter = _me?.hasVerificationBadge == true &&
                _mode == HomeMode.friends;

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

            
            _buildModePill(),

            
            if (_mode == HomeMode.nearby) _buildRadiusRow(),

            
            Expanded(child: _buildBody()),

            
            if (_mode == HomeMode.friends &&
                _users.isNotEmpty &&
                !_isLoading)
              _buildButtons(),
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

          
          _FilterIconButton(
            active: _verifiedOnly ||
                _gender != GenderFilter.all,
            onTap: _openFilterSheet,
          ),
        ],
      ),
    );
  }

  
  Widget _buildModePill() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withOpacity(0.06)
              : Colors.black.withOpacity(0.05),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            _PillTab(
              label: 'Для вас',
              icon: Icons.people_alt_rounded,
              selected: _mode == HomeMode.friends,
              onTap: () {
                if (_mode == HomeMode.friends) return;
                setState(() => _mode = HomeMode.friends);
                _loadUsers();
              },
            ),
            _PillTab(
              label: 'Рядом',
              icon: Icons.near_me_rounded,
              selected: _mode == HomeMode.nearby,
              onTap: () {
                if (_mode == HomeMode.nearby) return;
                setState(() => _mode = HomeMode.nearby);
                _loadUsers();
              },
            ),
          ],
        ),
      ),
    );
  }

  
  Widget _buildRadiusRow() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Row(
        children: [
          Icon(Icons.place_outlined,
              size: 15, color: scheme.onSurface.withOpacity(0.45)),
          const SizedBox(width: 4),
          Text(
            'Радиус',
            style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withOpacity(0.55)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 14),
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: _radiusKm,
                min: 2,
                max: 10,
                divisions: 8,
                activeColor: _kPrimary,
                inactiveColor: _kPrimary.withOpacity(0.18),
                onChanged: (v) => setState(() => _radiusKm = v),
                onChangeEnd: (_) => _loadUsers(),
              ),
            ),
          ),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${_radiusKm.toStringAsFixed(0)} км',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _kPrimary),
            ),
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

    if (_mode == HomeMode.nearby &&
        _me?.hasVerificationBadge != true) {
      return _buildGate(
        icon: Icons.verified_outlined,
        title: 'Только для верифицированных',
        body: 'Поиск людей рядом включается после прохождения '
            'верификации. Так безопаснее для всех.',
        actionLabel: 'К верификации',
        onAction: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const VerificationPage()),
        ),
      );
    }

    if (_mode == HomeMode.nearby && _me?.showNearby != true) {
      return _buildGate(
        icon: Icons.near_me_outlined,
        title: 'Включить поиск рядом',
        body: 'Вы пока не разрешили доступ к геолокации. Включите '
            'чтобы видеть людей рядом — отключить можно в любой момент.',
        actionLabel: 'Включить',
        onAction: _enableNearby,
      );
    }

    // Режим «Рядом»: если поблизости есть люди онлайн — показываем их
    // профили списком, а не свайп-карточки. Если онлайн никого нет —
    // показываем карту.
    if (_mode == HomeMode.nearby) {
      return _buildNearby();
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
              final distanceKm = _distanceByUid[user.uid];

              return Stack(
                key: ValueKey('card-${user.uid}'),
                children: [
                  ProfileCard(
                    key: ValueKey('pc-${user.uid}'),
                    user: user,
                    isLocalImage: isFakeUser,
                  ),
                  if (_mode == HomeMode.nearby && distanceKm != null)
                    Positioned(
                      top: 16,
                      left: 16,
                      child: _DistanceBadge(
                        distanceKm: distanceKm,
                        clampedTo2km: _radiusKm <= 2,
                      ),
                    ),
                ],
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

  // Список онлайн-профилей рядом, иначе — карта.
  Widget _buildNearby() {
    final online = _users.where((u) => u.isOnline).toList();
    if (online.isEmpty) {
      // Никого онлайн рядом — открываем карту.
      return const MapboxMapPage();
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: online.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final u = online[i];
        return _NearbyTile(
          user: u,
          distanceKm: _distanceByUid[u.uid],
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
          ),
        );
      },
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
              _mode == HomeMode.nearby
                  ? 'Никого в радиусе\n${_radiusKm.toStringAsFixed(0)} км'
                  : _verifiedOnly
                      ? 'Нет верифицированных'
                      : 'Анкеты закончились',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3),
            ),
            const SizedBox(height: 8),
            Text(
              _mode == HomeMode.nearby
                  ? 'Попробуйте увеличить радиус.'
                  : 'Вернитесь позже или измените фильтры.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withOpacity(0.5),
                  height: 1.5),
            ),
            const SizedBox(height: 28),
            if (_mode == HomeMode.nearby)
              TextButton(
                onPressed: _disableNearby,
                child: const Text('Отключить поиск рядом'),
              ),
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

  Widget _buildGate({
    required IconData icon,
    required String title,
    required String body,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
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
              child: Icon(icon, size: 34, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(body,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurface.withOpacity(0.6),
                    height: 1.5)),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: _kPrimary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 12),
              ),
              child: Text(actionLabel,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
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

class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? Colors.white.withOpacity(0.12) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            boxShadow: selected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected
                    ? _kPrimary
                    : (isDark
                        ? Colors.white.withOpacity(0.4)
                        : Colors.black.withOpacity(0.35)),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? _kPrimary
                      : (isDark
                          ? Colors.white.withOpacity(0.4)
                          : Colors.black.withOpacity(0.35)),
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

/// Плитка онлайн-профиля рядом (для режима «Рядом»).
class _NearbyTile extends StatelessWidget {
  const _NearbyTile({
    required this.user,
    required this.distanceKm,
    required this.onTap,
  });

  final UserModel user;
  final double? distanceKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar = (user.avatarUrl ?? '').isNotEmpty;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: scheme.surfaceVariant,
                    backgroundImage: hasAvatar
                        ? NetworkImage(user.avatarUrl!)
                        : null,
                    child: hasAvatar
                        ? null
                        : Icon(Icons.person,
                            color: scheme.onSurface.withOpacity(0.4)),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2EE6A1),
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: scheme.surface, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.nameAndAge,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (user.hasVerificationBadge) ...[
                          const SizedBox(width: 5),
                          const Icon(Icons.verified_rounded,
                              color: Color(0xFF4FC3F7), size: 16),
                        ],
                        if (user.isPro) ...[
                          const SizedBox(width: 5),
                          const _TierBadgeMini(
                              label: 'PRO', color: Color(0xFFFFC042)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if ((user.city ?? '').isNotEmpty) user.city!,
                        if (distanceKm != null)
                          GeoUtils.humanizeKm(distanceKm!),
                      ].join(' · '),
                      style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurface.withOpacity(0.55)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: scheme.onSurface.withOpacity(0.3)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Мини-бейдж уровня для списков.
class _TierBadgeMini extends StatelessWidget {
  const _TierBadgeMini({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4),
      ),
    );
  }
}

class _DistanceBadge extends StatelessWidget {
  const _DistanceBadge({
    required this.distanceKm,
    required this.clampedTo2km,
  });

  final double distanceKm;
  final bool clampedTo2km;

  @override
  Widget build(BuildContext context) {
    final label = clampedTo2km && distanceKm < 2
        ? 'рядом'
        : GeoUtils.humanizeKm(distanceKm);
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.45),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.near_me_rounded, size: 12, color: Colors.white),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600),
        ),
      ]),
    );
  }
}
