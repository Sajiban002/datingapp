
import 'dart:async';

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
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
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
  List<UserModel> _visibleUsers = [];

  bool? _appliedDark;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    themeController.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    themeController.removeListener(_onThemeChanged);
    _positionSub?.cancel();
    super.dispose();
  }

  void _onThemeChanged() {
    _applyMapStyle();
  }

  Future<void> _applyMapStyle() async {
    if (!_mapController.isCompleted) return;
    final c = await _mapController.future;
    final dark = themeController.isDark;
    if (_appliedDark == dark) return;
    _appliedDark = dark;
    await c.setMapStyle(mapStyleFor(isDark: dark));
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
    } catch (e) {
      _errorMessage = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _isVerified => _me?.hasVerificationBadge == true;

  Future<void> _agreeAndEnable() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Color(0xFFE0A800)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Внимание',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        content: Text(
          'Карта покажет другим пользователям, где ты находишься. '
          'Это может быть опасно — кто-то недобросовестный увидит '
          'твой примерный город. Включай только если точно понимаешь, '
          'что делаешь. Отключить можно в любой момент.',
          style: GoogleFonts.poppins(fontSize: 13.5, height: 1.45),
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
      setState(() => _showOnMap = true);

      _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 20,
        ),
      ).listen(_onPositionUpdate, onError: (_) {});

      await _reloadVisibleUsers();
      _recenterCamera();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка включения карты: $e')),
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
    if (mounted) {
      setState(() {
        _showOnMap = false;
        _markers = {};
        _visibleUsers = [];
      });
    }
  }

  void _onPositionUpdate(Position p) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _myLatLng = LatLng(p.latitude, p.longitude);

    FirebaseFirestore.instance.collection('users').doc(uid).set({
      'location': GeoPoint(p.latitude, p.longitude),
    }, SetOptions(merge: true)).catchError((_) {});

    _recenterCamera();
    _reloadVisibleUsers();
  }

  Future<void> _reloadVisibleUsers() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where('showOnMap', isEqualTo: true)
          .limit(50)
          .get();
      final users = snap.docs
          .map(UserModel.fromFirestore)
          .where((u) => u.uid != uid && u.location != null)
          .toList();
      final markers = <Marker>{};
      for (final u in users) {
        markers.add(Marker(
          markerId: MarkerId(u.uid),
          position: LatLng(u.location!.latitude, u.location!.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueRose,
          ),
          infoWindow: InfoWindow(
            title: u.name ?? 'Без имени',
            snippet: u.city ?? '',
          ),
        ));
      }
      if (_myLatLng != null) {
        markers.add(Marker(
          markerId: const MarkerId('me'),
          position: _myLatLng!,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          infoWindow: const InfoWindow(title: 'Ты здесь'),
        ));
      }
      if (!mounted) return;
      setState(() {
        _visibleUsers = users;
        _markers = markers;
      });
    } catch (_) {
    }
  }

  Future<void> _recenterCamera() async {
    if (_myLatLng == null) return;
    try {
      final c = await _mapController.future;
      c.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: _myLatLng!, zoom: 13),
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_errorMessage != null) {
      return Scaffold(body: _buildError());
    }
    if (!_isVerified) {
      return Scaffold(body: _buildVerificationGate());
    }
    if (!_showOnMap && !_agreedThisSession) {
      return Scaffold(body: _buildOptInGate());
    }
    return Scaffold(body: _buildMap());
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 56, color: Colors.redAccent),
          const SizedBox(height: 16),
          Text(
            _errorMessage ?? 'Что-то пошло не так',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.brandSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.verified_user_rounded,
                  size: 36, color: AppColors.brand),
            ),
            const SizedBox(height: 18),
            Text(
              'Карта — только для подтверждённых',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Чтобы видеть людей рядом и быть видимым на карте, '
              'нужно пройти верификацию в профиле. Это займёт пару минут '
              'и уберёт ботов.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13.5,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptInGate() {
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
                color: const Color(0xFFFFF4E0),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFD68A)),
              ),
              child: const Icon(Icons.place_outlined,
                  size: 36, color: Color(0xFFE0A800)),
            ),
            const SizedBox(height: 18),
            Text(
              'Показать себя на карте?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Ты увидишь только тех, кто тоже решил быть видимым. '
              'По умолчанию карта пустая — это нормально. Показать свою '
              'локацию может быть рискованно, поэтому мы просим явное '
              'согласие.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13.5,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _agreeAndEnable,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Включить карту'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 22, vertical: 14),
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
    final center = _myLatLng ?? const LatLng(51.1694, 71.4491);
    return Stack(
      children: [
        GoogleMap(
          onMapCreated: (c) {
            if (!_mapController.isCompleted) _mapController.complete(c);
            _applyMapStyle();
            _recenterCamera();
          },
          initialCameraPosition: CameraPosition(target: center, zoom: 13),
          markers: _markers,
          scrollGesturesEnabled: false,
          zoomGesturesEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          liteModeEnabled: false,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.people_alt_outlined,
                        color: AppColors.brand),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _visibleUsers.isEmpty
                            ? 'Пока никого рядом'
                            : 'Рядом: ${_visibleUsers.length}',
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: _showOnMap,
                      activeColor: AppColors.brand,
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
      ],
    );
  }
}
