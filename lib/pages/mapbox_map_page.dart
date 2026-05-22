// ─────────────────────────────────────────────────────────────────────────────
//  Mapbox Map Page — modern redesign
//  ─ Cleaner palette (less pink/grey), softer surfaces
//  ─ Animated profile sheet with blurred backdrop, photo hero & rich content
//  ─ Activity toasts: multiple types (like / view / match) with pop-in anim
//  ─ Slimmer top bar, custom slider, refined self & user pins
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/config/map_config.dart';
import 'package:dating_app/models/like_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ── Accent palette (used sparingly) ─────────────────────────────────────────
const _kAccent = Color(0xFFFF4D6D);      // primary action
const _kAccentSoft = Color(0xFFFF7A8E);  // soft variant for gradients
const _kBlue = Color(0xFF3D7EFF);        // chat / secondary action
const _kGreen = Color(0xFF22C58B);       // online / success
const _kAmber = Color(0xFFFFB020);       // profile view notif

// ── Activity toast types ────────────────────────────────────────────────────
enum _ToastType { like, view, match }

class _ToastData {
  const _ToastData({
    required this.type,
    required this.title,
    required this.subtitle,
    this.avatarUrl,
  });

  final _ToastType type;
  final String title;
  final String subtitle;
  final String? avatarUrl;

  Color get accent {
    switch (type) {
      case _ToastType.like:
        return _kAccent;
      case _ToastType.view:
        return _kAmber;
      case _ToastType.match:
        return _kGreen;
    }
  }

  IconData get icon {
    switch (type) {
      case _ToastType.like:
        return Icons.favorite_rounded;
      case _ToastType.view:
        return Icons.visibility_rounded;
      case _ToastType.match:
        return Icons.bolt_rounded;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class MapboxMapPage extends StatefulWidget {
  const MapboxMapPage({super.key});

  @override
  State<MapboxMapPage> createState() => _MapboxMapPageState();
}

class _MapboxMapPageState extends State<MapboxMapPage>
    with TickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();

  // ── Core state ────────────────────────────────────────────────────────────
  UserModel? _me;
  bool _loading = true;
  String? _errorMessage;
  bool _showOnMap = false;
  bool _agreedThisSession = false;
  double? _myLat;
  double? _myLng;
  List<UserModel> _visibleUsers = [];
  double _radiusKm = 5.0;
  double _zoom = 13;

  // ── Live streams ──────────────────────────────────────────────────────────
  StreamSubscription<UserModel>? _userSub;
  StreamSubscription<List<LikeRequestModel>>? _likesSub;
  final Set<String> _seenLikeIds = {};
  bool _likesInitialized = false;

  // ── Profile overlay ───────────────────────────────────────────────────────
  UserModel? _selectedUser;
  double? _selectedDistKm;
  late final AnimationController _sheetCtrl;
  late final AnimationController _backdropCtrl;

  // ── Toast queue (one at a time, latest first) ─────────────────────────────
  final List<_ToastData> _toastQueue = [];
  _ToastData? _toast;
  late final AnimationController _toastCtrl;
  bool _toastBusy = false;

  @override
  void initState() {
    super.initState();
    themeController.addListener(_refresh);

    _sheetCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 420));
    _backdropCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 280));
    _toastCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 380));

    _bootstrap();
  }

  @override
  void dispose() {
    themeController.removeListener(_refresh);
    _sheetCtrl.dispose();
    _backdropCtrl.dispose();
    _toastCtrl.dispose();
    _userSub?.cancel();
    _likesSub?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ── Bootstrap ─────────────────────────────────────────────────────────────
  Future<void> _bootstrap() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw Exception('Пользователь не авторизован');

      _me = await _firestoreService.getUserProfile(uid);

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      _showOnMap = (doc.data()?['showOnMap'] as bool?) ?? false;
      final stored = doc.data()?['location'];
      if (stored is GeoPoint) {
        _myLat = stored.latitude;
        _myLng = stored.longitude;
      }

      // Live verification status — unlock map when approved without restart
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

      // Real Firestore-driven like notifications
      _likesSub = _firestoreService.getIncomingLikeRequestsStream(uid).listen(
        (requests) {
          final newIds = requests.map((r) => r.id).toSet();
          if (!_likesInitialized) {
            _seenLikeIds.addAll(newIds);
            _likesInitialized = true;
            return;
          }
          for (final req in requests) {
            if (!_seenLikeIds.contains(req.id)) {
              _seenLikeIds.add(req.id);
              _enqueueToast(_ToastData(
                type: _ToastType.like,
                title: req.senderName,
                subtitle: 'отправил(-а) вам лайк',
                avatarUrl: req.senderAvatarUrl.isNotEmpty
                    ? req.senderAvatarUrl
                    : null,
              ));
            }
          }
        },
        onError: (_) {},
      );

      // TODO: when profile-view tracking is added on the backend,
      // subscribe here and call _enqueueToast(_ToastType.view, ...)
    } catch (e) {
      _errorMessage = e.toString();
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_showOnMap && _errorMessage == null) {
      await _refreshLocation();
      await _reloadVisible();
    }
  }

  bool get _isVerified => _me?.hasVerificationBadge == true;

  // ── Toast pipeline ────────────────────────────────────────────────────────
  void _enqueueToast(_ToastData data) {
    _toastQueue.add(data);
    if (!_toastBusy) _drainToastQueue();
  }

  Future<void> _drainToastQueue() async {
    _toastBusy = true;
    while (mounted && _toastQueue.isNotEmpty) {
      final next = _toastQueue.removeAt(0);
      setState(() => _toast = next);
      HapticFeedback.lightImpact();
      await _toastCtrl.forward(from: 0);
      await Future.delayed(const Duration(milliseconds: 3200));
      if (!mounted) break;
      await _toastCtrl.reverse();
      if (!mounted) break;
      setState(() => _toast = null);
      await Future.delayed(const Duration(milliseconds: 120));
    }
    _toastBusy = false;
  }

  // ── Profile overlay ───────────────────────────────────────────────────────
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

  // ── Map helpers ───────────────────────────────────────────────────────────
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
      if (loc == null) throw Exception('Не удалось определить локацию');
      _myLat = loc.latitude;
      _myLng = loc.longitude;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'showOnMap': true,
        'location': GeoPoint(loc.latitude, loc.longitude),
        'city': loc.city,
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() => _showOnMap = true);
      await _reloadVisible();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Не удалось включить карту: $e'),
      ));
    }
  }

  Future<void> _stopSharing() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({'showOnMap': false}, SetOptions(merge: true));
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
          .limit(50)
          .get();
      final users = snap.docs
          .map(UserModel.fromFirestore)
          .where((u) => u.uid != uid && u.location != null)
          .where((u) =>
              _distanceKm(_myLat!, _myLng!, u.location!.latitude,
                  u.location!.longitude) <=
              _radiusKm)
          .toList();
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

  // ── Build ─────────────────────────────────────────────────────────────────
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
        // ── Map + pins ──────────────────────────────────────────────────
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

        // ── Blurred backdrop (tap to dismiss) ───────────────────────────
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

        // ── Profile sheet ───────────────────────────────────────────────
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
                onClose: _closeProfile,
                onMessage: _closeProfile,
                onLike: () {
                  final name = _selectedUser?.name ?? '';
                  _closeProfile();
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

        // ── Top bar ─────────────────────────────────────────────────────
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

        // ── Toast (anchored under top bar) ──────────────────────────────
        if (_toast != null)
          Positioned(
            top: topCardBottom + 8,
            left: 14,
            right: 14,
            child: _ActivityToast(data: _toast!, controller: _toastCtrl),
          ),

        // ── My-location FAB ─────────────────────────────────────────────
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

        // ── Radius slider card ──────────────────────────────────────────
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

// ─── Mapbox static image ─────────────────────────────────────────────────────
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
    if (lat == null || lng == null) return Container(color: bg);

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
        // Soft top/bottom vignette so UI surfaces float nicely above the map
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

// ─── Self-pin (your avatar with soft pulse) ──────────────────────────────────
class _SelfPin extends StatefulWidget {
  const _SelfPin({this.me});
  final UserModel? me;

  @override
  State<_SelfPin> createState() => _SelfPinState();
}

class _SelfPinState extends State<_SelfPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2200))
      ..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.me?.mainPhoto;
    final initial = (widget.me?.name?.isNotEmpty == true)
        ? widget.me!.name![0].toUpperCase()
        : '●';

    return SizedBox(
      width: 110,
      height: 110,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Expanding rings
          AnimatedBuilder(
            animation: _ctrl,
            builder: (_, __) {
              final t = _ctrl.value;
              return Stack(alignment: Alignment.center, children: [
                _ring(t),
                _ring((t + 0.5) % 1.0),
              ]);
            },
          ),
          // Avatar
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: _kAccent, width: 3),
              boxShadow: [
                BoxShadow(
                  color: _kAccent.withOpacity(0.45),
                  blurRadius: 18,
                  spreadRadius: 1,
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
        ],
      ),
    );
  }

  Widget _ring(double t) {
    final size = 58 + t * 50;
    final opacity = (1 - t).clamp(0.0, 1.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: _kAccent.withOpacity(opacity * 0.55),
          width: 2,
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
                  fontSize: 22,
                  fontWeight: FontWeight.w800)),
        ),
      );
}

// ─── Other user pin ──────────────────────────────────────────────────────────
class _UserMapPin extends StatefulWidget {
  const _UserMapPin({
    required this.user,
    required this.distKm,
    required this.onTap,
  });

  final UserModel user;
  final double distKm;
  final VoidCallback onTap;

  @override
  State<_UserMapPin> createState() => _UserMapPinState();
}

class _UserMapPinState extends State<_UserMapPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    final delay = Duration(
        milliseconds:
            (math.Random(widget.user.uid.hashCode).nextDouble() * 1400)
                .toInt());
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2200));
    Future.delayed(delay, () {
      if (mounted) _ctrl.repeat();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String get _distLabel =>
      widget.distKm < 1 ? '<1 км' : '${widget.distKm.toStringAsFixed(1)} км';

  @override
  Widget build(BuildContext context) {
    final photo = widget.user.mainPhoto;
    final initial = (widget.user.name?.isNotEmpty == true)
        ? widget.user.name![0].toUpperCase()
        : '?';

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: SizedBox(
          width: 56,
          height: 72,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // Expanding pulse ring
              AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) {
                  final t = _ctrl.value;
                  final size = 50 + t * 26;
                  final opacity = (1 - t).clamp(0.0, 1.0) * 0.55;
                  return Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _kAccent.withOpacity(opacity),
                        width: 2,
                      ),
                    ),
                  );
                },
              ),
              // Avatar
              Container(
                width: 50,
                height: 50,
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kAccentSoft,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.30),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: photo != null
                      ? Image.network(photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _buildInitial(initial))
                      : _buildInitial(initial),
                ),
              ),
              // Online dot
              if (widget.user.isOnline)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: _kGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
              // Distance pill
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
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

// ─── Profile sheet (modern, photo-led card) ──────────────────────────────────
class _MapProfileSheet extends StatelessWidget {
  const _MapProfileSheet({
    required this.user,
    required this.distKm,
    required this.onClose,
    required this.onMessage,
    required this.onLike,
  });

  final UserModel user;
  final double distKm;
  final VoidCallback onClose;
  final VoidCallback onMessage;
  final VoidCallback onLike;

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
          // Drag handle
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
          // Photo hero
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(children: [
                SizedBox(
                  height: 230,
                  width: double.infinity,
                  child: photo != null
                      ? Image.network(photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _defaultPhoto(scheme))
                      : _defaultPhoto(scheme),
                ),
                // Bottom gradient
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.75)
                          ],
                          stops: const [0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                // Name + badges
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(user.nameAndAge,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.5)),
                              ),
                              const SizedBox(width: 6),
                              GenderIcon(
                                  gender: user.gender,
                                  size: 20,
                                  onDark: true),
                              if (user.hasVerificationBadge) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified_rounded,
                                    color: Colors.white, size: 18),
                              ],
                            ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          _badge(_distLabel, _kAccent,
                              Icons.location_on_rounded),
                          if (user.isOnline) ...[
                            const SizedBox(width: 6),
                            _badge('Онлайн', _kGreen, Icons.circle),
                          ],
                        ]),
                      ]),
                ),
                // Close button
                Positioned(
                  top: 10,
                  right: 10,
                  child: GestureDetector(
                    onTap: onClose,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded,
                          color: Colors.white, size: 18),
                    ),
                  ),
                ),
              ]),
            ),
          ),

          // Info
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (user.city != null && user.city!.isNotEmpty)
                    Row(children: [
                      Icon(Icons.location_city_rounded,
                          size: 15,
                          color: scheme.onSurface.withOpacity(0.5)),
                      const SizedBox(width: 5),
                      Text(user.city!,
                          style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurface.withOpacity(0.65))),
                    ]),
                  if (user.about != null && user.about!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(user.about!,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            color: scheme.onSurface.withOpacity(0.85),
                            height: 1.45)),
                  ],
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: _SheetButton(
                          icon: Icons.chat_bubble_rounded,
                          label: 'Написать',
                          color: _kBlue,
                          onTap: onMessage),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SheetButton(
                          icon: Icons.favorite_rounded,
                          label: 'Лайк',
                          color: _kAccent,
                          onTap: onLike,
                          gradient: const [_kAccent, _kAccentSoft]),
                    ),
                  ]),
                  const SizedBox(height: 4),
                ]),
          ),
        ],
      ),
    );
  }

  Widget _defaultPhoto(ColorScheme scheme) => Container(
        color: scheme.surfaceVariant,
        child: Center(
            child: Icon(Icons.person_rounded,
                size: 72, color: scheme.onSurface.withOpacity(0.3))),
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

// ─── Sheet button ────────────────────────────────────────────────────────────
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

// ─── Activity toast — modern card with accent rail + avatar pop-in ───────────
class _ActivityToast extends StatelessWidget {
  const _ActivityToast({required this.data, required this.controller});
  final _ToastData data;
  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? scheme.surface : Colors.white;

    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        final v = controller.value.clamp(0.0, 1.0).toDouble();
        final t = Curves.easeOutBack.transform(v);
        return Transform.translate(
          offset: Offset(0, -30 * (1 - t)),
          child: Opacity(
            opacity: v,
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              alignment: Alignment.topCenter,
              child: _buildCard(bg, scheme),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(Color bg, ColorScheme scheme) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.20),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Accent rail
            Container(
              width: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [data.accent, data.accent.withOpacity(0.4)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(children: [
                  // Avatar
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: data.accent.withOpacity(0.12),
                          border: Border.all(
                              color: data.accent.withOpacity(0.35),
                              width: 1.5),
                        ),
                        child: ClipOval(
                          child: data.avatarUrl != null
                              ? Image.network(data.avatarUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      _fallbackIcon())
                              : _fallbackIcon(),
                        ),
                      ),
                      // Type chip
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: data.accent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Icon(data.icon,
                            color: Colors.white, size: 10),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(data.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                              height: 1.2,
                            )),
                        const SizedBox(height: 1),
                        Text(data.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurface.withOpacity(0.65),
                              height: 1.2,
                            )),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: scheme.onSurface.withOpacity(0.35), size: 20),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackIcon() => Container(
        color: data.accent.withOpacity(0.12),
        child: Icon(data.icon, color: data.accent, size: 20),
      );
}

// ─── Round icon button (FAB-like) ────────────────────────────────────────────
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
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 4,
      shape: const CircleBorder(),
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(icon, color: color, size: 22),
        ),
      ),
    );
  }
}

// ─── Glass card (frosted surface) ────────────────────────────────────────────
class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface.withOpacity(0.86),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: Theme.of(context).dividerColor.withOpacity(0.5)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.14),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
