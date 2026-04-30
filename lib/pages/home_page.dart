
import 'package:appinio_swiper/appinio_swiper.dart';
import 'package:dating_app/models/user_model.dart';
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

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();
  final AppinioSwiperController _swiperController = AppinioSwiperController();

  HomeMode _mode = HomeMode.friends;
  GenderFilter _gender = GenderFilter.all;
  double _radiusKm = 5.0;

  List<UserModel> _users = [];
  final Map<String, double> _distanceByUid = {};

  bool _isLoading = true;
  bool _verifiedOnly = false;
  UserModel? _me;

  @override
  void initState() {
    super.initState();
    _loadMeAndUsers();
  }

  @override
  void dispose() {
    _swiperController.dispose();
    super.dispose();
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
      );
      if (!mounted) return;
      setState(() {
        _users = users.isNotEmpty ? users : _getFakeUsers();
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

      final searchRadius = _radiusKm.clamp(0.1, 50.0);
      final nearby = await _firestoreService.getNearbyProfiles(
        currentUserId,
        myLat: myLat,
        myLng: myLng,
        radiusKm: searchRadius,
        gender: _gender.firestoreValue,
      );

      if (!mounted) return;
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
        title: const Text('Включить поиск людей рядом?'),
        content: const Text(
          'Приложение будет использовать вашу геолокацию, чтобы '
          'показывать других пользователей неподалёку и показывать '
          'вас в их списке. Локация используется только для расчёта '
          'расстояния — точный адрес никому не показывается.\n\n'
          'Вы можете отключить это в любой момент.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Включить'),
          ),
        ],
      ),
    );
    if (agreed != true) return;

    final loc = await _locationService.getCurrentLocation();
    if (loc == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Не удалось получить локацию'),
        ));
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
      final scheme = Theme.of(context).colorScheme;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Этот фильтр доступен только верифицированным. '
          'Пройдите верификацию в настройках.',
          style: TextStyle(color: scheme.surface),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.onSurface,
      ));
      return;
    }
    setState(() => _verifiedOnly = !_verifiedOnly);
    _loadUsers();
  }

  void _onSwipe(int previousIndex, int targetIndex, SwiperActivity activity) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || previousIndex >= _users.length) return;

    final swipedUser = _users[previousIndex];
    if (swipedUser.uid.startsWith('fake')) return;
    if (activity is! Swipe) return;

    final isLiked = activity.direction == AxisDirection.right;

    if (isLiked) {
      _firestoreService.sendLikeRequest(currentUser.uid, swipedUser.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Запрос отправлен ${swipedUser.name}'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }

    _firestoreService.recordSwipe(
      currentUser.uid,
      swipedUser.uid,
      isLiked,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildModeSwitcher(),
            if (_mode == HomeMode.nearby) _buildRadiusControls(),
            Expanded(child: _buildBody()),
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    final canFilter = _me?.hasVerificationBadge == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ListenableBuilder(
            listenable: themeController,
            builder: (_, __) => SunMoonToggle(
              isDark: themeController.isDark,
              onChanged: (_) => themeController.toggle(),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_fire_department_rounded,
                  color: Theme.of(context).colorScheme.primary, size: 26),
              const SizedBox(width: 6),
              Text(
                'Spark',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GenderFilterButton(
                value: _gender,
                onTap: _openGenderSheet,
              ),
              const SizedBox(width: 6),
              _VerifiedFilterButton(
                active: _verifiedOnly,
                enabled: canFilter && _mode == HomeMode.friends,
                onTap: _toggleVerifiedOnly,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openGenderSheet() async {
    final scheme = Theme.of(context).colorScheme;
    final selected = await showModalBottomSheet<GenderFilter>(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget tile(GenderFilter v, IconData ic, String label) {
          final active = _gender == v;
          return ListTile(
            leading: Icon(
              ic,
              color: active ? scheme.primary : scheme.onSurface,
            ),
            title: Text(
              label,
              style: TextStyle(
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? scheme.primary : scheme.onSurface,
              ),
            ),
            trailing: active
                ? Icon(Icons.check_rounded, color: scheme.primary)
                : null,
            onTap: () => Navigator.of(ctx).pop(v),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Кого показывать',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              tile(GenderFilter.all, Icons.wc_rounded, 'Все'),
              tile(GenderFilter.male, Icons.male_rounded, 'Парни'),
              tile(GenderFilter.female, Icons.female_rounded, 'Девушки'),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (selected != null && selected != _gender) {
      setState(() => _gender = selected);
      _loadUsers();
    }
  }

  Widget _buildModeSwitcher() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SegmentedButton<HomeMode>(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
        ),
        segments: const [
          ButtonSegment(
            value: HomeMode.friends,
            icon: Icon(Icons.people_alt_outlined, size: 18),
            label: Text('Друзья'),
          ),
          ButtonSegment(
            value: HomeMode.nearby,
            icon: Icon(Icons.near_me_outlined, size: 18),
            label: Text('Рядом'),
          ),
        ],
        selected: {_mode},
        onSelectionChanged: (set) {
          final next = set.first;
          if (next == _mode) return;
          setState(() => _mode = next);
          _loadUsers();
        },
      ),
    );
  }

  Widget _buildRadiusControls() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.place_outlined,
                  size: 18, color: scheme.onSurface.withOpacity(0.6)),
              const SizedBox(width: 6),
              Text(
                'Радиус: ${_radiusKm.toStringAsFixed(_radiusKm < 10 ? 1 : 0)} км',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const Spacer(),
              Text(
                _radiusKm < 2
                    ? 'очень близко'
                    : _radiusKm < 5
                        ? 'рядом'
                        : _radiusKm < 8
                            ? 'в городе'
                            : 'по городу',
                style: TextStyle(
                  color: scheme.onSurface.withOpacity(0.5),
                  fontSize: 12,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: _radiusKm,
              min: 0.5,
              max: 10,
              divisions: 19,
              label: '${_radiusKm.toStringAsFixed(1)} км',
              onChanged: (v) => setState(() => _radiusKm = v),
              onChangeEnd: (_) => _loadUsers(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary),
      );
    }

    if (_mode == HomeMode.nearby && _me?.hasVerificationBadge != true) {
      return _buildGate(
        icon: Icons.verified_outlined,
        title: 'Только для верифицированных',
        body:
            'Поиск людей рядом включается после прохождения верификации. '
            'Это безопаснее и для вас, и для тех, кого вы встретите.',
        actionLabel: 'К верификации',
        onAction: () => Navigator.of(context).pushNamed('/verification'),
      );
    }

    if (_mode == HomeMode.nearby && _me?.showNearby != true) {
      return _buildGate(
        icon: Icons.near_me_outlined,
        title: 'Включить поиск рядом',
        body:
            'Вы пока не согласились показывать свою локацию. Включите, '
            'чтобы видеть соседей и быть видимыми для них. Можно '
            'отключить в любой момент.',
        actionLabel: 'Включить',
        onAction: _enableNearby,
      );
    }

    if (_users.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(CupertinoIcons.heart_slash,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 20),
              Text(
                _mode == HomeMode.nearby
                    ? 'Никого в радиусе ${_radiusKm.toStringAsFixed(1)} км'
                    : _verifiedOnly
                        ? 'Нет верифицированных'
                        : 'Анкеты закончились',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _mode == HomeMode.nearby
                    ? 'Попробуйте увеличить радиус.'
                    : 'Вернитесь позже или измените настройки.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.6),
                      height: 1.5,
                    ),
              ),
              const SizedBox(height: 24),
              if (_mode == HomeMode.nearby)
                TextButton.icon(
                  onPressed: _disableNearby,
                  icon: const Icon(Icons.toggle_off_outlined),
                  label: const Text('Отключить поиск рядом'),
                ),
              ElevatedButton.icon(
                onPressed: _loadUsers,
                icon: const Icon(Icons.refresh),
                label: const Text('Обновить'),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4, left: 4, right: 4),
      child: AppinioSwiper(
        controller: _swiperController,
        cardCount: _users.length,
        onSwipeEnd: _onSwipe,
        cardBuilder: (context, index) {
          final user = _users[index];
          final isFakeUser = user.uid.startsWith('fake');
          final distanceKm = _distanceByUid[user.uid];
          return Stack(
            children: [
              ProfileCard(user: user, isLocalImage: isFakeUser),
              if (_mode == HomeMode.nearby && distanceKm != null)
                Positioned(
                  top: 16,
                  left: 16,
                  child: _DistanceBadge(
                    distanceKm: distanceKm,
                    clampedTo2km: _radiusKm < 2,
                  ),
                ),
            ],
          );
        },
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
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: scheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withOpacity(0.7),
                    height: 1.45,
                  ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    if (_users.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _actionButton(
            icon: Icons.close_rounded,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
            size: 58,
            onTap: _swiperController.swipeLeft,
          ),
          _actionButton(
            icon: Icons.favorite_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 58,
            onTap: _swiperController.swipeRight,
          ),
        ],
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required Color color,
    required double size,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: CircleBorder(
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Icon(icon, color: color, size: size * 0.48),
          ),
        ),
      ),
    );
  }
}

class _GenderFilterButton extends StatelessWidget {
  const _GenderFilterButton({
    required this.value,
    required this.onTap,
  });

  final GenderFilter value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = value != GenderFilter.all;

    final iconData = switch (value) {
      GenderFilter.all => Icons.tune_rounded,
      GenderFilter.male => Icons.male_rounded,
      GenderFilter.female => Icons.female_rounded,
    };

    final iconColor =
        active ? scheme.primary : scheme.onSurface;
    final bg =
        active ? scheme.primary.withOpacity(0.12) : scheme.surface;
    final borderColor = active
        ? scheme.primary.withOpacity(0.4)
        : Theme.of(context).dividerColor;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(iconData, color: iconColor, size: 20),
        ),
      ),
    );
  }
}

class _VerifiedFilterButton extends StatelessWidget {
  const _VerifiedFilterButton({
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = !enabled
        ? scheme.onSurface.withOpacity(0.3)
        : active
            ? AppColors.success
            : scheme.onSurface;
    final bg = active
        ? AppColors.success.withOpacity(0.12)
        : scheme.surface;
    final borderColor = active
        ? AppColors.success.withOpacity(0.4)
        : Theme.of(context).dividerColor;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            active
                ? Icons.verified_rounded
                : Icons.verified_outlined,
            color: iconColor,
            size: 20,
          ),
        ),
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
        ? 'рядом, ближе 2 км'
        : GeoUtils.humanizeKm(distanceKm);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.near_me_outlined, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
