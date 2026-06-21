

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/config/map_config.dart';
import 'package:dating_app/models/avatar_frame.dart';
import 'package:dating_app/models/like_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/avatar_frame_page.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/widgets/avatar_frame_view.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:dating_app/widgets/profile_card.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _kAccent = Color(0xFFFF4D6D);
const _kAccentSoft = Color(0xFFFF7A8E);
const _kBlue = Color(0xFF3D7EFF);
const _kGreen = Color(0xFF22C58B);

class MapboxMapPage extends StatefulWidget {
  const MapboxMapPage({super.key, this.activeNotifier});

  
  
  
  
  
  final ValueListenable<bool>? activeNotifier;

  @override
  State<MapboxMapPage> createState() => _MapboxMapPageState();
}

class _MapboxMapPageState extends State<MapboxMapPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();

  
  UserModel? _me;
  bool _loading = true;
  String? _errorMessage;
  bool _showOnMap = false;
  bool _agreedThisSession = false;
  // Пользователь сознательно оставил трансляцию включённой, уходя с карты.
  bool _shareWhileAway = false;
  bool _leavePromptOpen = false;
  double? _myLat;
  double? _myLng;
  List<UserModel> _visibleUsers = [];
  double _radiusKm = 5.0;
  double _zoom = 13;

  
  
  
  
  
  Timer? _heartbeatTimer;
  static const Duration _heartbeatInterval = Duration(seconds: 30);
  static const Duration _activeThreshold = Duration(minutes: 2);

  
  StreamSubscription<UserModel>? _userSub;
  StreamSubscription<List<LikeRequestModel>>? _likesSub;
  // Кто лайкнул меня — для бейджа «Лайкнул(а) вас» и инбокса лайков.
  final Set<String> _likedMeUids = {};
  // Накопленные входящие лайки (до 150) для инбокса «Вас лайкнули».
  List<LikeRequestModel> _incomingLikes = [];

  UserModel? _selectedUser;
  double? _selectedDistKm;
  late final AnimationController _sheetCtrl;
  late final AnimationController _backdropCtrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    themeController.addListener(_refresh);
    widget.activeNotifier?.addListener(_onActiveChanged);

    _sheetCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 420));
    _backdropCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 280));

    _bootstrap();
  }

  bool get _isMapTabActive => widget.activeNotifier?.value ?? true;

  void _onActiveChanged() {
    if (!mounted) return;
    if (_isMapTabActive) {
      // Вернулись на карту — возобновляем трансляцию, если она включена.
      _shareWhileAway = false;
      if (_showOnMap) _startHeartbeat();
    } else {
      // Уходим с карты. Если геолокация включена — спрашиваем пользователя.
      if (_showOnMap && !_shareWhileAway) {
        _promptLeaveWhileSharing();
      } else if (!_showOnMap) {
        _stopHeartbeat(markInactive: true);
      }
      // Если пользователь уже выбрал «оставить» — heartbeat продолжает идти.
    }
  }

  // Уходим со страницы карты с включённой геолокацией: предлагаем выключить.
  Future<void> _promptLeaveWhileSharing() async {
    if (_leavePromptOpen) return;
    _leavePromptOpen = true;
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Геолокация ещё включена'),
        content: const Text(
            'Вы ушли с карты, но другие пользователи всё ещё могут видеть вас '
            'рядом. Оставить трансляцию или выключить её?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Выключить')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Оставить')),
        ],
      ),
    );
    _leavePromptOpen = false;
    if (!mounted) return;
    if (keep == true) {
      _shareWhileAway = true;
      _startHeartbeat(); // продолжаем вещать, пока пользователь не выключит
    } else {
      await _stopSharing();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    themeController.removeListener(_refresh);
    widget.activeNotifier?.removeListener(_onActiveChanged);
    _stopHeartbeat(markInactive: true);
    _sheetCtrl.dispose();
    _backdropCtrl.dispose();
    _userSub?.cancel();
    _likesSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    
    
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _stopHeartbeat(markInactive: true);
    } else if (state == AppLifecycleState.resumed &&
        _showOnMap &&
        (_isMapTabActive || _shareWhileAway)) {
      _startHeartbeat();
    }
  }

  
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _pulseHeartbeat(); 
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) => _pulseHeartbeat());
  }

  Future<void> _pulseHeartbeat() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set(
        {'mapLastActiveAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
    } catch (_) {
      
    }
  }

  void _stopHeartbeat({bool markInactive = false}) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    if (markInactive) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        
        
        FirebaseFirestore.instance.collection('users').doc(uid).set(
          {'mapLastActiveAt': null},
          SetOptions(merge: true),
        ).catchError((_) {});
      }
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  
  Future<void> _bootstrap() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw Exception('Пользователь не авторизован');

      _me = await _firestoreService.getUserProfile(uid);

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      // Трансляция геолокации действует только в пределах текущей сессии.
      // Не доверяем сохранённому showOnMap при входе — иначе пользователь
      // оказывается виден на карте сразу после логина. Если флаг остался
      // включённым с прошлой сессии (или после краша) — гасим его.
      final persistedShare = (doc.data()?['showOnMap'] as bool?) ?? false;
      _showOnMap = false;
      if (persistedShare) {
        unawaited(FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set({'showOnMap': false, 'mapLastActiveAt': null},
                SetOptions(merge: true))
            .catchError((_) {}));
      }
      final stored = doc.data()?['location'];
      if (stored is GeoPoint) {
        _myLat = stored.latitude;
        _myLng = stored.longitude;
      }

      
      _userSub = _firestoreService.getUserProfileStream(uid).listen(
        (updatedMe) {
          if (!mounted) return;
          final wasVerified = _me?.hasVerificationBadge ?? false;
          setState(() => _me = updatedMe);
          if (!wasVerified &&
              updatedMe.hasVerificationBadge &&
              _showOnMap &&
              _myLat != null) {
            _reloadVisible();
          }
        },
        onError: (_) {},
      );

      
      // Входящие лайки: ведём множество «кто меня лайкнул» (для бейджа) и
      // копим список для инбокса «Вас лайкнули» (до 150). Сами баннеры о новых
      // лайках показывает глобальный InAppBanner с анти-спамом — здесь их не
      // дублируем, иначе на карте было бы по два уведомления на один лайк.
      _likesSub = _firestoreService.getIncomingLikeRequestsStream(uid).listen(
        (requests) {
          if (!mounted) return;
          setState(() {
            _likedMeUids
              ..clear()
              ..addAll(requests.map((r) => r.senderId));
            _incomingLikes =
                requests.length > 150 ? requests.sublist(0, 150) : requests;
          });
        },
        onError: (_) {},
      );

      
      
    } catch (e) {
      _errorMessage = e.toString();
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_showOnMap && _errorMessage == null) {
      if (_isMapTabActive) _startHeartbeat();
      await _refreshLocation();
      await _reloadVisible();
    }
  }

  bool get _isVerified => _me?.hasVerificationBadge == true;

  // Открыть экран кастомизации рамки аватара. После сохранения сразу обновляем
  // свою метку на карте новой рамкой.
  Future<void> _openFrameCustomizer() async {
    final me = _me;
    if (me == null) return;
    HapticFeedback.selectionClick();
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => AvatarFramePage(user: me)),
    );
    if (result != null && mounted) {
      setState(() => _me = me.copyWith(avatarFrame: result));
    }
  }

  // Открыть инбокс «Вас лайкнули»: накопленные входящие лайки (до 150), можно
  // убрать каждый или открыть мини-профиль и ответить взаимностью.
  void _openLikesInbox() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LikesInboxSheet(
        service: _firestoreService,
        receiverId: uid,
        myLat: _myLat,
        myLng: _myLng,
        distanceKm: _distanceKm,
        onOpenUser: _openProfile,
      ),
    );
  }


  Future<void> _openProfile(UserModel user, double distKm) async {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedUser = user;
      _selectedDistKm = distKm;
    });
    _backdropCtrl.forward(from: 0);
    await Future.delayed(const Duration(milliseconds: 40));
    _sheetCtrl.forward(from: 0);
  }

  Future<void> _closeProfile() async {
    await Future.wait([_sheetCtrl.reverse(), _backdropCtrl.reverse()]);
    if (mounted) setState(() => _selectedUser = null);
  }

  
  Future<void> _agreeAndEnable() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          Icon(Icons.shield_outlined,
              color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          const Text('Показать на карте'),
        ]),
        content: const Text(
          'Карта покажет вашу примерную точку другим. '
          'Точный адрес не показывается. Отключить можно в любой момент.',
          style: TextStyle(fontSize: 13.5, height: 1.45),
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
    if (ok != true) return;
    setState(() => _agreedThisSession = true);
    await _startSharing();
  }

  Future<void> _startSharing() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final loc = await _locationService.getCurrentLocation();
      if (loc == null) throw LocationException('Не удалось определить местоположение');
      _myLat = loc.latitude;
      _myLng = loc.longitude;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'showOnMap': true,
        'location': GeoPoint(loc.latitude, loc.longitude),
        'city': loc.city,
        'mapLastActiveAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() => _showOnMap = true);
      if (_isMapTabActive) _startHeartbeat();
      await _reloadVisible();
    } catch (e) {
      if (!mounted) return;
      // Не удалось получить геопозицию — возвращаемся к экрану включения,
      // чтобы не показывать пустую серую карту.
      setState(() => _agreedThisSession = false);
      final friendly = e is LocationException
          ? e.message
          : 'Не удалось включить карту. Попробуйте позже.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(friendly),
        action: SnackBarAction(
          label: 'Повторить',
          onPressed: _startSharing,
        ),
      ));
    }
  }

  Future<void> _stopSharing() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _stopHeartbeat(markInactive: true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set(
        {'showOnMap': false, 'mapLastActiveAt': null},
        SetOptions(merge: true),
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _showOnMap = false;
      _visibleUsers = [];
    });
  }

  Future<void> _refreshLocation() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final loc = await _locationService.getCurrentLocation();
      if (loc == null) return;
      _myLat = loc.latitude;
      _myLng = loc.longitude;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'location': GeoPoint(loc.latitude, loc.longitude),
        'city': loc.city,
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {});
      await _reloadVisible();
    } catch (_) {}
  }

  Future<void> _reloadVisible() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _myLat == null || _myLng == null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('showOnMap', isEqualTo: true)
          .limit(80)
          .get();

      final cutoff = DateTime.now().subtract(_activeThreshold);

      final users = snap.docs.where((doc) {
        final data = doc.data();
        
        final priv = data['privacy'];
        if (priv is Map && priv['hideFromCards'] == true) return false;
        
        final lastActive = data['mapLastActiveAt'];
        if (lastActive is! Timestamp) return false;
        if (lastActive.toDate().isBefore(cutoff)) return false;
        return true;
      }).map(UserModel.fromFirestore).where((u) {
        if (u.uid == uid) return false;
        if (u.location == null) return false;
        final dist = _distanceKm(
          _myLat!,
          _myLng!,
          u.location!.latitude,
          u.location!.longitude,
        );
        return dist <= _radiusKm;
      }).toList();

      if (!mounted) return;
      setState(() => _visibleUsers = users);
    } catch (_) {}
  }

  double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    double toRad(double d) => d * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLon = toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.asin(math.min(1.0, math.sqrt(a)));
  }

  double _zoomForRadius(double km) {
    if (km <= 2) return 14;
    if (km <= 4) return 13;
    if (km <= 6) return 12.5;
    if (km <= 8) return 12;
    return 11.5;
  }

  Offset _latlngToScreen(
    double lat,
    double lng,
    double centerLat,
    double centerLng,
    double zoom,
    double screenW,
    double screenH,
  ) {
    final scale = 256.0 * math.pow(2, zoom);
    final pixPerLng = scale / 360.0;
    double mercY(double latDeg) {
      final rad = latDeg * math.pi / 180;
      return math.log(math.tan(math.pi / 4 + rad / 2));
    }

    final pixPerMerc = scale / (2 * math.pi);
    final dx = (lng - centerLng) * pixPerLng;
    final dy = (mercY(centerLat) - mercY(lat)) * pixPerMerc;
    return Offset(screenW / 2 + dx, screenH / 2 + dy);
  }

  
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator()));
    }
    if (_errorMessage != null) return Scaffold(body: _buildError());
    if (!_isVerified) return Scaffold(body: _buildVerificationGate());
    if (!_showOnMap && !_agreedThisSession) {
      return Scaffold(body: _buildOptInGate());
    }
    return Scaffold(body: _buildMap());
  }

  Widget _buildError() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child:
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.error_outline_rounded, size: 56, color: scheme.error),
        const SizedBox(height: 16),
        const Text('Не удалось открыть карту. Попробуйте позже.',
            textAlign: TextAlign.center),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () {
            setState(() {
              _loading = true;
              _errorMessage = null;
            });
            _bootstrap();
          },
          child: const Text('Повторить'),
        ),
      ]),
    );
  }

  Widget _buildVerificationGate() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.10),
                shape: BoxShape.circle),
            child: Icon(Icons.verified_user_rounded,
                size: 36, color: scheme.primary),
          ),
          const SizedBox(height: 18),
          Text('Карта — только для подтверждённых',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface)),
          const SizedBox(height: 10),
          Text(
              'Пройдите верификацию в профиле. '
              'После одобрения карта откроется автоматически.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5,
                  color: scheme.onSurface.withOpacity(0.65),
                  height: 1.45)),
        ]),
      ),
    );
  }

  Widget _buildOptInGate() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.10),
                shape: BoxShape.circle),
            child:
                Icon(Icons.place_outlined, size: 36, color: scheme.primary),
          ),
          const SizedBox(height: 18),
          Text('Показать себя на карте?',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface)),
          const SizedBox(height: 10),
          Text(
              'Видны будут только те, кто тоже включил карту. '
              'Точный адрес не показывается.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5,
                  color: scheme.onSurface.withOpacity(0.65),
                  height: 1.45)),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: _agreeAndEnable,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Включить карту'),
          ),
        ]),
      ),
    );
  }

  Widget _buildMap() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final safeTop = MediaQuery.of(context).padding.top;
    final topCardBottom = safeTop + 12 + 52.0;

    return Stack(
      children: [
        
        Positioned.fill(
          child: LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            return Stack(
              fit: StackFit.expand,
              children: [
                _MapboxImage(
                  lat: _myLat,
                  lng: _myLng,
                  zoom: _zoom,
                  isDark: isDark,
                  width: w.toInt(),
                  height: h.toInt(),
                ),
                Center(child: _SelfPin(me: _me)),
                if (_myLat != null && _myLng != null)
                  ..._visibleUsers.map((user) {
                    final pos = _latlngToScreen(
                      user.location!.latitude,
                      user.location!.longitude,
                      _myLat!,
                      _myLng!,
                      _zoom,
                      w,
                      h,
                    );
                    if (pos.dx < -40 ||
                        pos.dx > w + 40 ||
                        pos.dy < -40 ||
                        pos.dy > h + 40) {
                      return const SizedBox.shrink();
                    }
                    final dist = _distanceKm(
                      _myLat!,
                      _myLng!,
                      user.location!.latitude,
                      user.location!.longitude,
                    );
                    return Positioned(
                      left: pos.dx - 28,
                      top: pos.dy - 28,
                      child: _UserMapPin(
                        user: user,
                        distKm: dist,
                        onTap: () => _openProfile(user, dist),
                      ),
                    );
                  }),
              ],
            );
          }),
        ),

        
        if (_selectedUser != null)
          AnimatedBuilder(
            animation: _backdropCtrl,
            builder: (_, __) {
              final v = _backdropCtrl.value;
              return GestureDetector(
                onTap: _closeProfile,
                child: BackdropFilter(
                  filter:
                      ImageFilter.blur(sigmaX: 8 * v, sigmaY: 8 * v),
                  child: Container(
                      color: Colors.black.withOpacity(0.55 * v)),
                ),
              );
            },
          ),

        
        if (_selectedUser != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedBuilder(
              animation: _sheetCtrl,
              builder: (_, child) {
                final t = Curves.easeOutCubic.transform(_sheetCtrl.value);
                return Transform.translate(
                  offset: Offset(0, (1 - t) * 60),
                  child: Opacity(opacity: t, child: child),
                );
              },
              child: _MapProfileSheet(
                user: _selectedUser!,
                distKm: _selectedDistKm ?? 0,
                likedMe: _likedMeUids.contains(_selectedUser!.uid),
                onClose: _closeProfile,
                onOpen: () {
                  final u = _selectedUser!;
                  _closeProfile();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
                  );
                },
                onLike: () async {
                  final u = _selectedUser;
                  if (u == null) return;
                  final myUid = FirebaseAuth.instance.currentUser?.uid;
                  final name = u.name ?? '';
                  _closeProfile();
                  if (myUid == null || myUid == u.uid) return;
                  await _firestoreService.sendLikeRequest(myUid, u.uid);
                  await _firestoreService.recordSwipe(myUid, u.uid, true);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: _kAccent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    content: Row(children: [
                      const Icon(Icons.favorite_rounded,
                          color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Text('Лайк отправлен $name',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ));
                },
              ),
            ),
          ),

        
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _GlassCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  child: Row(children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: scheme.primary.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.travel_explore_rounded,
                          size: 18, color: scheme.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _visibleUsers.isEmpty
                                ? 'Никого рядом'
                                : 'Рядом ${_visibleUsers.length} ${_pluralPeople(_visibleUsers.length)}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Радиус ${_radiusKm.toStringAsFixed(0)} км',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurface.withOpacity(0.55),
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: _showOnMap,
                      activeColor: scheme.primary,
                      onChanged: (v) async {
                        if (v) {
                          await _agreeAndEnable();
                        } else {
                          await _stopSharing();
                        }
                      },
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),


        if (_selectedUser == null)
          Positioned(
            top: topCardBottom + 10,
            right: 14,
            child: Column(
              children: [
                _MapActionButton(
                  icon: Icons.auto_awesome_rounded,
                  color: scheme.primary,
                  onTap: _openFrameCustomizer,
                ),
                const SizedBox(height: 10),
                _MapActionButton(
                  icon: Icons.favorite_rounded,
                  color: _kAccent,
                  onTap: _openLikesInbox,
                  badgeCount: _incomingLikes.length,
                ),
              ],
            ),
          ),


        if (_selectedUser == null)
          Positioned(
            right: 14,
            bottom: 208,
            child: _RoundIconButton(
              icon: Icons.my_location_rounded,
              color: scheme.primary,
              onTap: _refreshLocation,
            ),
          ),

        
        if (_selectedUser == null)
          Positioned(
            left: 14,
            right: 14,
            bottom: 18,
            child: _GlassCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.tune_rounded,
                          size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        'Зона поиска',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                          letterSpacing: 0.1,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.primary.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_radiusKm.toStringAsFixed(0)} км',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ]),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 20),
                        thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 9),
                        activeTrackColor: scheme.primary,
                        inactiveTrackColor:
                            scheme.onSurface.withOpacity(0.10),
                        thumbColor: scheme.primary,
                      ),
                      child: Slider(
                        value: _radiusKm,
                        min: 2,
                        max: 10,
                        divisions: 8,
                        label: '${_radiusKm.toStringAsFixed(0)} км',
                        onChanged: (v) => setState(() {
                          _radiusKm = v;
                          _zoom = _zoomForRadius(v);
                        }),
                        onChangeEnd: (_) async => await _reloadVisible(),
                      ),
                    ),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('2 км',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  color:
                                      scheme.onSurface.withOpacity(0.45))),
                          Text('10 км',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  color:
                                      scheme.onSurface.withOpacity(0.45))),
                        ]),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _pluralPeople(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'человек';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return 'человека';
    }
    return 'человек';
  }
}

class _MapboxImage extends StatelessWidget {
  const _MapboxImage({
    required this.lat,
    required this.lng,
    required this.zoom,
    required this.isDark,
    required this.width,
    required this.height,
  });

  final double? lat;
  final double? lng;
  final double zoom;
  final bool isDark;
  final int width;
  final int height;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF0B0B10) : const Color(0xFFEFEAE0);
    if (lat == null || lng == null) {
      return Container(
        color: bg,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 14),
            Text('Определяем местоположение…',
                style: TextStyle(
                    fontSize: 13,
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.55))),
          ]),
        ),
      );
    }

    final w = width.clamp(64, 1280);
    final h = height.clamp(64, 1280);
    final style =
        isDark ? MapConfig.mapboxStyleDark : MapConfig.mapboxStyleLight;
    final url =
        'https://api.mapbox.com/styles/v1/$style/static/$lng,$lat,${zoom.toStringAsFixed(1)},0/${w}x$h@2x?access_token=${MapConfig.mapboxAccessToken}';

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          url,
          fit: BoxFit.cover,
          loadingBuilder: (_, child, prog) => prog == null
              ? child
              : Container(
                  color: bg,
                  child: Center(
                    child: CircularProgressIndicator(
                        color: Theme.of(context).colorScheme.primary),
                  ),
                ),
          errorBuilder: (_, __, ___) => Container(
            color: bg,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.public_off_rounded,
                    color: Theme.of(context).colorScheme.primary, size: 48),
                const SizedBox(height: 12),
                const Text('Не удалось загрузить карту',
                    style: TextStyle(fontSize: 13)),
              ]),
            ),
          ),
        ),
        
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(isDark ? 0.22 : 0.06),
                    Colors.transparent,
                    Colors.black.withOpacity(isDark ? 0.28 : 0.10),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SelfPin extends StatelessWidget {
  const _SelfPin({this.me});
  final UserModel? me;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Мягкий ореол «это вы».
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kAccent.withOpacity(0.10),
            ),
          ),
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kAccent.withOpacity(0.12),
            ),
          ),
          // Аватар в выбранной рамке — своя метка анимируется.
          AvatarFrameView(
            frameId: me?.avatarFrame ?? 'none',
            size: 64,
            imageUrl: me?.mainPhoto,
            initial: me?.name,
          ),
        ],
      ),
    );
  }
}

class _UserMapPin extends StatelessWidget {
  const _UserMapPin({
    required this.user,
    required this.distKm,
    required this.onTap,
  });

  final UserModel user;
  final double distKm;
  final VoidCallback onTap;

  String get _distLabel =>
      distKm < 1 ? '<1 км' : '${distKm.toStringAsFixed(1)} км';

  @override
  Widget build(BuildContext context) {
    final photo = user.mainPhoto;
    final initial = (user.name?.isNotEmpty == true)
        ? user.name![0].toUpperCase()
        : '?';
    // Кольцо-подсказка по рамке: у обладателей платной рамки — её цвет.
    // Полная анимация рамки играет в мини-профиле, а не на карте (плавность).
    final frame = AvatarFrame.byId(user.avatarFrame);
    final framed = frame.kind != AvatarFrameKind.none;
    final ringColor = framed ? frame.colors.first : Colors.white;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 56,
        height: 72,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: 50,
              height: 50,
              margin: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _kAccentSoft,
                border: Border.all(
                    color: ringColor, width: framed ? 3 : 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                  if (framed)
                    BoxShadow(
                      color: ringColor.withOpacity(0.55),
                      blurRadius: 9,
                    ),
                ],
              ),
              child: ClipOval(
                child: photo != null
                    ? Image.network(photo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _buildInitial(initial))
                    : _buildInitial(initial),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.72),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _distLabel,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitial(String initial) => Container(
        color: _kAccentSoft,
        child: Center(
          child: Text(initial,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700)),
        ),
      );
}

class _MapProfileSheet extends StatelessWidget {
  const _MapProfileSheet({
    required this.user,
    required this.distKm,
    required this.likedMe,
    required this.onClose,
    required this.onLike,
    required this.onOpen,
  });

  final UserModel user;
  final double distKm;
  final bool likedMe;
  final VoidCallback onClose;
  final VoidCallback onLike;
  final VoidCallback onOpen;

  String get _distLabel =>
      distKm < 1 ? 'менее 1 км' : '${distKm.toStringAsFixed(1)} км';

  @override
  Widget build(BuildContext context) {
    final photo = user.mainPhoto;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 22),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 40,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.18),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          
          // Шапка: аватар в рамке + имя/бейджи и кнопка закрытия.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onOpen,
                  child: AvatarFrameView(
                    frameId: user.avatarFrame,
                    size: 88,
                    imageUrl: photo,
                    initial: user.name,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(
                              user.nameAndAge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          GenderIcon(
                            gender: user.gender,
                            size: 19,
                            onDark:
                                Theme.of(context).brightness == Brightness.dark,
                          ),
                          if (user.hasVerificationBadge) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified_rounded,
                                color: Color(0xFF4FC3F7), size: 18),
                          ],
                          if (user.isPro) ...[
                            const SizedBox(width: 6),
                            _tierBadge('PRO', const Color(0xFFFFC042)),
                          ] else if (user.isPlus) ...[
                            const SizedBox(width: 6),
                            _tierBadge('PLUS', const Color(0xFF8E7BFF)),
                          ],
                        ]),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          _badge(_distLabel, _kAccent,
                              Icons.location_on_rounded),
                          if (likedMe)
                            _badge('Лайкнул(а) вас', _kGreen,
                                Icons.favorite_rounded),
                        ]),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onClose,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.close_rounded,
                        color: scheme.onSurface.withOpacity(0.7), size: 18),
                  ),
                ),
              ],
            ),
          ),

          
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: SizedBox(
              height: 190,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Музыка слева-снизу.
                  Expanded(
                    child: _MapMusicColumn(
                        albums: user.favoriteAlbums ?? const []),
                  ),
                  const SizedBox(width: 12),
                  // Статичная мини-карточка справа — как в свайпе.
                  AspectRatio(
                    aspectRatio: 3 / 4,
                    child: ProfileCard(
                      user: user,
                      enableTap: false,
                      // Музыка уже показана в колонке слева — на мини-карточке
                      // не дублируем.
                      showMusic: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(children: [
              Expanded(
                child: _SheetButton(
                    icon: Icons.person_rounded,
                    label: 'Профиль',
                    color: _kBlue,
                    onTap: onOpen),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SheetButton(
                    icon: Icons.favorite_rounded,
                    label: 'Кинуть сердечко',
                    color: _kAccent,
                    onTap: onLike,
                    gradient: const [_kAccent, _kAccentSoft]),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _tierBadge(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5)),
      );

  Widget _badge(String label, Color color, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.92),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 11),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Колонка «Музыка» в мини-профиле на карте: до трёх любимых альбомов с
/// обложками. Если музыки нет — аккуратная заглушка.
class _MapMusicColumn extends StatelessWidget {
  const _MapMusicColumn({required this.albums});
  final List<FavoriteAlbum> albums;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (albums.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: scheme.surfaceVariant.withOpacity(0.5),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_outlined,
                size: 26, color: scheme.onSurface.withOpacity(0.4)),
            const SizedBox(height: 6),
            Text('Музыка не указана',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5, color: scheme.onSurface.withOpacity(0.5))),
          ],
        ),
      );
    }
    final shown = albums.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.library_music_rounded,
              size: 14, color: scheme.onSurface.withOpacity(0.6)),
          const SizedBox(width: 5),
          Text('Музыка',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface.withOpacity(0.7))),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Expanded(child: _MiniAlbumTile(album: shown[i])),
        ],
      ],
    );
  }
}

class _MiniAlbumTile extends StatelessWidget {
  const _MiniAlbumTile({required this.album});
  final FavoriteAlbum album;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasArt = album.imageUrl != null && album.imageUrl!.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasArt)
            Image.network(album.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: scheme.surfaceVariant))
          else
            Container(color: scheme.surfaceVariant),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x99000000)],
                  stops: [0.4, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 6,
            child: Text(album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.gradient,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final List<Color>? gradient;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(16);
    return InkWell(
      onTap: onTap,
      borderRadius: shape,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null ? color : null,
          gradient: gradient != null
              ? LinearGradient(
                  colors: gradient!,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight)
              : null,
          borderRadius: shape,
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5)),
              ]),
        ),
      ),
    );
  }
}


/// Круглая кнопка-действие на карте (рамка/лайки) с опциональным счётчиком.
class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? scheme.surface.withOpacity(0.94) : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border:
                  Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                constraints: const BoxConstraints(minWidth: 18),
                decoration: BoxDecoration(
                  color: _kAccent,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: bg, width: 1.5),
                ),
                child: Text(
                  badgeCount > 99 ? '99+' : '$badgeCount',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Инбокс «Вас лайкнули»: накопленные входящие лайки (до 150). Каждый можно
/// убрать (свайп-заявка удаляется) или открыть мини-профиль и ответить
/// взаимностью. Список живой — обновляется через тот же поток лайков.
class _LikesInboxSheet extends StatefulWidget {
  const _LikesInboxSheet({
    required this.service,
    required this.receiverId,
    required this.myLat,
    required this.myLng,
    required this.distanceKm,
    required this.onOpenUser,
  });

  final FirestoreService service;
  final String receiverId;
  final double? myLat;
  final double? myLng;
  final double Function(double, double, double, double) distanceKm;
  final void Function(UserModel user, double distKm) onOpenUser;

  @override
  State<_LikesInboxSheet> createState() => _LikesInboxSheetState();
}

class _LikesInboxSheetState extends State<_LikesInboxSheet> {
  bool _opening = false;

  Future<void> _openUser(String senderId) async {
    if (_opening) return;
    _opening = true;
    final user = await widget.service.getUserProfile(senderId);
    final lat = widget.myLat;
    final lng = widget.myLng;
    final loc = user?.location;
    double dist = 0;
    if (user != null && lat != null && lng != null && loc != null) {
      dist = widget.distanceKm(lat, lng, loc.latitude, loc.longitude);
    }
    if (!mounted) return;
    _opening = false;
    if (user == null) return;
    Navigator.of(context).pop();
    widget.onOpenUser(user, dist);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 14, 8),
                child: Row(
                  children: [
                    const Icon(Icons.favorite_rounded,
                        color: _kAccent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Вас лайкнули',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: scheme.onSurface.withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.close_rounded,
                            size: 17,
                            color: scheme.onSurface.withOpacity(0.7)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<LikeRequestModel>>(
                  stream:
                      widget.service.getIncomingLikeRequestsStream(widget.receiverId),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final all = snapshot.data ?? const <LikeRequestModel>[];
                    final likes =
                        all.length > 150 ? all.sublist(0, 150) : all;
                    if (likes.isEmpty) return _empty(scheme);
                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      itemCount: likes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _LikeRow(
                        request: likes[i],
                        onOpen: () => _openUser(likes[i].senderId),
                        onRemove: () =>
                            widget.service.declineLikeRequest(likes[i].id),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _empty(ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: _kAccent.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.favorite_border_rounded,
                  color: _kAccent, size: 30),
            ),
            const SizedBox(height: 14),
            Text(
              'Пока никто не лайкнул',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Лайки от других людей появятся здесь — до 150 сразу.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: scheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LikeRow extends StatelessWidget {
  const _LikeRow({
    required this.request,
    required this.onOpen,
    required this.onRemove,
  });

  final LikeRequestModel request;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avatar = request.senderAvatarUrl;
    return Material(
      color: scheme.surfaceVariant.withOpacity(0.30),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceVariant,
                  border:
                      Border.all(color: _kAccent.withOpacity(0.5), width: 2),
                ),
                child: ClipOval(
                  child: avatar.isNotEmpty
                      ? Image.network(avatar,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _ph(scheme))
                      : _ph(scheme),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Лайкнул(а) вас — откройте профиль',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurface.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withOpacity(0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.close_rounded,
                      size: 18, color: scheme.onSurface.withOpacity(0.55)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ph(ColorScheme scheme) => Icon(Icons.person_rounded,
      color: scheme.onSurface.withOpacity(0.4), size: 26);
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface.withOpacity(0.92)
            : Colors.white.withOpacity(0.94),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.4),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}
