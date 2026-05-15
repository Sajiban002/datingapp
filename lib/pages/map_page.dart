import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/theme/map_styles.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> with WidgetsBindingObserver {
  final Completer<GoogleMapController> _mapController = Completer();
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();

  UserModel? _me;
  bool _loading = true;
  String? _errorMessage;

  bool _agreedThisSession = false;
  bool _showOnMap = false;

  LatLng? _myLatLng;
  StreamSubscription<Position>? _positionSub;

  Set<Marker> _markers = {};
  Set<Circle> _circles = {};
  List<UserModel> _visibleUsers = [];

  bool? _appliedDark;

  final Map<String, BitmapDescriptor> _avatarMarkerCache = {};
  final Set<String> _avatarMarkerInFlight = {};

  double _radiusKm = 5.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
    themeController.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    themeController.removeListener(_onThemeChanged);
    _positionSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Из бэкграунда вернулись — обновим точку, вдруг человек уехал.
    if (state == AppLifecycleState.resumed && _showOnMap) {
      _refreshMyLocation();
    }
  }

  void _onThemeChanged() => _applyMapStyle();

  Future<void> _applyMapStyle() async {
    if (!_mapController.isCompleted) return;
    try {
      final c = await _mapController.future;
      final dark = themeController.isDark;
      _appliedDark = dark;
      await c.setMapStyle(mapStyleFor(isDark: dark));
    } catch (_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyMapStyle();
      });
    }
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
      _showOnMap = (doc.data()?['showOnMap'] as bool?) ?? false;

      final stored = doc.data()?['location'];
      if (stored is GeoPoint) {
        _myLatLng = LatLng(stored.latitude, stored.longitude);
      }
    } catch (e) {
      _errorMessage = e.toString();
    }
    if (!mounted) return;
    setState(() => _loading = false);

    if (_showOnMap && _errorMessage == null) {
      _refreshMyLocation();
      _reloadVisibleUsers();
      _startWatchingPosition();
    }
  }

  bool get _isVerified => _me?.hasVerificationBadge == true;

  Future<void> _refreshMyLocation() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final loc = await _locationService.getCurrentLocation();
      if (loc == null) return;
      _myLatLng = LatLng(loc.latitude, loc.longitude);
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'location': GeoPoint(loc.latitude, loc.longitude),
        'city': loc.city,
      }, SetOptions(merge: true));
      if (!mounted) return;
      _rebuildOverlays();
      _recenterCamera();
      await _reloadVisibleUsers();
    } catch (_) {}
  }

  void _startWatchingPosition() {
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 25,
      ),
    ).listen(_onPositionUpdate, onError: (_) {});
  }

  Future<void> _agreeAndEnable() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: AppColors.brand),
            SizedBox(width: 10),
            Text('Показать на карте'),
          ],
        ),
        content: const Text(
          'Карта покажет вашу примерную точку другим пользователям. '
          'Никаких точных адресов — только приблизительный район. '
          'Отключить можно в любой момент.',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brand,
              foregroundColor: Colors.white,
            ),
            child: const Text('Понимаю, включить'),
          ),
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
      _myLatLng = LatLng(loc.latitude, loc.longitude);
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'showOnMap': true,
        'location': GeoPoint(loc.latitude, loc.longitude),
        'city': loc.city,
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() => _showOnMap = true);
      _startWatchingPosition();
      await _reloadVisibleUsers();
      _rebuildOverlays();
      _recenterCamera();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Не удалось включить карту: $e'),
        ),
      );
    }
  }

  Future<void> _stopSharing() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _positionSub?.cancel();
    _positionSub = null;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({'showOnMap': false}, SetOptions(merge: true));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _showOnMap = false;
      _markers = {};
      _circles = {};
      _visibleUsers = [];
    });
  }

  void _onPositionUpdate(Position p) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _myLatLng = LatLng(p.latitude, p.longitude);
    FirebaseFirestore.instance.collection('users').doc(uid).set({
      'location': GeoPoint(p.latitude, p.longitude),
    }, SetOptions(merge: true)).catchError((_) {});
    _rebuildOverlays();
    _reloadVisibleUsers();
  }

  Future<void> _reloadVisibleUsers() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _myLatLng == null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('showOnMap', isEqualTo: true)
          .limit(50)
          .get();
      final users = snap.docs
          .map(UserModel.fromFirestore)
          .where((u) => u.uid != uid && u.location != null)
          .where((u) {
        // Фильтр по выбранному радиусу (2–10 км).
        final km = _distanceKm(
          _myLatLng!.latitude,
          _myLatLng!.longitude,
          u.location!.latitude,
          u.location!.longitude,
        );
        return km <= _radiusKm;
      }).toList();
      if (!mounted) return;
      setState(() => _visibleUsers = users);
      _rebuildOverlays();
    } catch (_) {}
  }

  void _rebuildOverlays() {
    final markers = <Marker>{};
    final circles = <Circle>{};

    if (_myLatLng != null) {
      circles.add(Circle(
        circleId: const CircleId('safety'),
        center: _myLatLng!,
        radius: _radiusKm * 1000,
        strokeColor: AppColors.brand.withOpacity(0.55),
        strokeWidth: 2,
        fillColor: AppColors.brand.withOpacity(0.10),
      ));
      markers.add(Marker(
        markerId: const MarkerId('me'),
        position: _myLatLng!,
        icon: _iconFor(
          url: _me?.avatarUrl,
          ring: AppColors.brand,
        ),
        infoWindow: const InfoWindow(title: 'Вы здесь'),
        anchor: const Offset(0.5, 0.5),
        zIndex: 10,
      ));
    }
    for (final u in _visibleUsers) {
      markers.add(Marker(
        markerId: MarkerId(u.uid),
        position: LatLng(u.location!.latitude, u.location!.longitude),
        icon: _iconFor(
          url: u.avatarUrl,
          ring: const Color(0xFFFF8A80),
        ),
        infoWindow: InfoWindow(
          title: u.name ?? 'Без имени',
          snippet: u.city ?? '',
        ),
        anchor: const Offset(0.5, 0.5),
      ));
    }
    if (!mounted) return;
    setState(() {
      _markers = markers;
      _circles = circles;
    });
  }

  BitmapDescriptor _iconFor({String? url, required Color ring}) {
    final key = '${url ?? ""}|${ring.value}';
    final cached = _avatarMarkerCache[key];
    if (cached != null) return cached;
    if (!_avatarMarkerInFlight.contains(key)) {
      _avatarMarkerInFlight.add(key);
      _buildAvatarMarker(url: url, ring: ring).then((bd) {
        _avatarMarkerInFlight.remove(key);
        if (!mounted) return;
        _avatarMarkerCache[key] = bd;
        _rebuildOverlays();
      }).catchError((_) {
        _avatarMarkerInFlight.remove(key);
      });
    }
    return BitmapDescriptor.defaultMarkerWithHue(
      ring == AppColors.brand
          ? BitmapDescriptor.hueAzure
          : BitmapDescriptor.hueRose,
    );
  }

  Future<ui.Image> _loadNetworkImage(String url) {
    final completer = Completer<ui.Image>();
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (e, st) {
        if (!completer.isCompleted) completer.completeError(e);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  Future<BitmapDescriptor> _buildAvatarMarker({
    String? url,
    required Color ring,
  }) async {
    ui.Image? avatar;
    if (url != null && url.isNotEmpty) {
      try {
        avatar = await _loadNetworkImage(url);
      } catch (_) {
        avatar = null;
      }
    }

    const double logical = 64;
    const double dpr = 3.0;
    final pxSize = (logical * dpr).toInt();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(dpr, dpr);

    final center = const Offset(logical / 2, logical / 2);
    const double outerR = logical / 2 - 1;
    const double ringWidth = 4.0;
    const double innerR = outerR - ringWidth;

    canvas.drawShadow(
      Path()
        ..addOval(Rect.fromCircle(center: center, radius: outerR)),
      Colors.black.withOpacity(0.45),
      3,
      false,
    );

    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = ring
        ..isAntiAlias = true,
    );

    canvas.drawCircle(
      center,
      innerR + 1,
      Paint()
        ..color = Colors.white
        ..isAntiAlias = true,
    );

    if (avatar != null) {
      final w = avatar.width.toDouble();
      final h = avatar.height.toDouble();
      final s = w < h ? w : h;
      final src = Rect.fromLTWH((w - s) / 2, (h - s) / 2, s, s);
      final dst = Rect.fromCircle(center: center, radius: innerR);

      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: innerR)),
      );
      canvas.drawImageRect(
        avatar,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();
    } else {
      canvas.drawCircle(
        center,
        innerR,
        Paint()
          ..color = ring.withOpacity(0.28)
          ..isAntiAlias = true,
      );
      final iconPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(Icons.person.codePoint),
          style: TextStyle(
            fontSize: innerR,
            fontFamily: Icons.person.fontFamily,
            package: Icons.person.fontPackage,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      iconPainter.paint(
        canvas,
        Offset(
          center.dx - iconPainter.width / 2,
          center.dy - iconPainter.height / 2,
        ),
      );
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(pxSize, pxSize);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return BitmapDescriptor.fromBytes(bytes!.buffer.asUint8List());
  }

  Future<void> _recenterCamera() async {
    if (_myLatLng == null) return;
    try {
      final c = await _mapController.future;
      c.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: _myLatLng!,
            zoom: _zoomForRadius(_radiusKm),
          ),
        ),
      );
    } catch (_) {}
  }

  double _zoomForRadius(double km) {
    if (km <= 2) return 14;
    if (km <= 4) return 13;
    if (km <= 6) return 12.5;
    if (km <= 8) return 12;
    return 11.5;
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
    final c = 2 * math.asin(math.min(1.0, math.sqrt(a)));
    return r * c;
  }

  // -------------- UI --------------

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 56, color: scheme.error),
          const SizedBox(height: 16),
          Text(
            'Не удалось открыть карту. Попробуйте позже.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurface),
          ),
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
        ],
      ),
    );
  }

  Widget _buildVerificationGate() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.verified_user_rounded,
                  size: 36, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            Text(
              'Карта — только для подтверждённых',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Пройдите верификацию в профиле — это пару минут '
              'и убирает ботов и фейков.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: scheme.onSurface.withOpacity(0.65),
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptInGate() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.place_outlined,
                  size: 36, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            Text(
              'Показать себя на карте?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Видны будут только те, кто тоже включил карту. '
              'Точный адрес не показывается — только приблизительная точка.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: scheme.onSurface.withOpacity(0.65),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            ElevatedButton.icon(
              onPressed: _agreeAndEnable,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Включить карту'),
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap() {
    final scheme = Theme.of(context).colorScheme;
    final center = _myLatLng ?? const LatLng(51.1694, 71.4491);

    return Stack(
      children: [
        GoogleMap(
          onMapCreated: (c) {
            if (!_mapController.isCompleted) _mapController.complete(c);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _applyMapStyle();
              _recenterCamera();
            });
          },
          initialCameraPosition: CameraPosition(
            target: center,
            zoom: _zoomForRadius(_radiusKm),
          ),
          markers: _markers,
          circles: _circles,
          // Включаем нормальные жесты — без них карта была статичной картинкой.
          scrollGesturesEnabled: true,
          zoomGesturesEnabled: true,
          rotateGesturesEnabled: true,
          tiltGesturesEnabled: false,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
          buildingsEnabled: true,
          padding: const EdgeInsets.only(top: 96, bottom: 220),
        ),

        // Верхняя плашка: количество людей + переключатель.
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
                      horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.people_alt_outlined, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _visibleUsers.isEmpty
                              ? 'Никого в радиусе ${_radiusKm.toStringAsFixed(0)} км'
                              : 'В радиусе ${_radiusKm.toStringAsFixed(0)} км: ${_visibleUsers.length}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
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
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Кнопка «вернуться к себе» — рекенгер по GPS.
        Positioned(
          right: 14,
          bottom: 218,
          child: Material(
            color: scheme.surface,
            elevation: 4,
            shape: const CircleBorder(),
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () async {
                await _refreshMyLocation();
                _recenterCamera();
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(Icons.my_location_rounded, color: scheme.primary),
              ),
            ),
          ),
        ),

        // Нижняя плашка с радиусом 2–10 км.
        Positioned(
          left: 14,
          right: 14,
          bottom: 18,
          child: _GlassCard(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.adjust_rounded,
                          size: 18, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        'Зона поиска',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: scheme.primary.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_radiusKm.toStringAsFixed(0)} км',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 18),
                    ),
                    child: Slider(
                      value: _radiusKm,
                      min: 2,
                      max: 10,
                      divisions: 8,
                      activeColor: scheme.primary,
                      label: '${_radiusKm.toStringAsFixed(0)} км',
                      onChanged: (v) {
                        setState(() => _radiusKm = v);
                        _rebuildOverlays();
                      },
                      onChangeEnd: (_) async {
                        await _reloadVisibleUsers();
                        _recenterCamera();
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('2 км',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurface.withOpacity(0.5),
                          )),
                      Text('10 км',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurface.withOpacity(0.5),
                          )),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}
