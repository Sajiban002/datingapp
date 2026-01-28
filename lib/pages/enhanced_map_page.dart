// lib/pages/enhanced_map_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/services/map_service.dart';
import 'package:dating_app/widgets/map_user_card.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:dating_app/widgets/map_user_card.dart';

class EnhancedMapPage extends StatefulWidget {
  const EnhancedMapPage({Key? key}) : super(key: key);

  @override
  State<EnhancedMapPage> createState() => _EnhancedMapPageState();
}

class _EnhancedMapPageState extends State<EnhancedMapPage> with SingleTickerProviderStateMixin {
  final Completer<GoogleMapController> _mapController = Completer();
  final FirestoreService _firestoreService = FirestoreService();
  final LocationService _locationService = LocationService();

  Set<Marker> _markers = {};
  LocationData? _currentLocation;
  bool _isLoading = true;
  String? _errorMessage;
  UserModel? _currentUser;
  List<UserModel> _nearbyUsers = [];
  UserModel? _selectedUser;
  bool _showUsersList = false;
  double _currentZoom = 12;

  late AnimationController _animationController;
  late Animation<Offset> _slideAnimation;

  // Фильтры
  double _radiusKm = 50.0;
  bool _showOnlineOnly = false;
  bool _showVerifiedOnly = false;

  // Темная тема карты
  static const String _darkMapStyle = '''
  [
    {
      "elementType": "geometry",
      "stylers": [{"color": "#1d2c4d"}]
    },
    {
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#8ec3b9"}]
    },
    {
      "elementType": "labels.text.stroke",
      "stylers": [{"color": "#1a3646"}]
    },
    {
      "featureType": "administrative.country",
      "elementType": "geometry.stroke",
      "stylers": [{"color": "#4b6878"}]
    },
    {
      "featureType": "administrative.land_parcel",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#64779e"}]
    },
    {
      "featureType": "administrative.province",
      "elementType": "geometry.stroke",
      "stylers": [{"color": "#4b6878"}]
    },
    {
      "featureType": "landscape.man_made",
      "elementType": "geometry.stroke",
      "stylers": [{"color": "#334e87"}]
    },
    {
      "featureType": "landscape.natural",
      "elementType": "geometry",
      "stylers": [{"color": "#023e58"}]
    },
    {
      "featureType": "poi",
      "elementType": "geometry",
      "stylers": [{"color": "#283d6a"}]
    },
    {
      "featureType": "poi",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#6f9ba5"}]
    },
    {
      "featureType": "poi",
      "elementType": "labels.text.stroke",
      "stylers": [{"color": "#1d2c4d"}]
    },
    {
      "featureType": "poi.park",
      "elementType": "geometry.fill",
      "stylers": [{"color": "#023e58"}]
    },
    {
      "featureType": "poi.park",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#3C7680"}]
    },
    {
      "featureType": "road",
      "elementType": "geometry",
      "stylers": [{"color": "#304a7d"}]
    },
    {
      "featureType": "road",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#98a5be"}]
    },
    {
      "featureType": "road",
      "elementType": "labels.text.stroke",
      "stylers": [{"color": "#1d2c4d"}]
    },
    {
      "featureType": "road.highway",
      "elementType": "geometry",
      "stylers": [{"color": "#2c6675"}]
    },
    {
      "featureType": "road.highway",
      "elementType": "geometry.stroke",
      "stylers": [{"color": "#255763"}]
    },
    {
      "featureType": "road.highway",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#b0d5ce"}]
    },
    {
      "featureType": "road.highway",
      "elementType": "labels.text.stroke",
      "stylers": [{"color": "#023e58"}]
    },
    {
      "featureType": "transit",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#98a5be"}]
    },
    {
      "featureType": "transit",
      "elementType": "labels.text.stroke",
      "stylers": [{"color": "#1d2c4d"}]
    },
    {
      "featureType": "transit.line",
      "elementType": "geometry.fill",
      "stylers": [{"color": "#283d6a"}]
    },
    {
      "featureType": "transit.station",
      "elementType": "geometry",
      "stylers": [{"color": "#3a4762"}]
    },
    {
      "featureType": "water",
      "elementType": "geometry",
      "stylers": [{"color": "#0e1626"}]
    },
    {
      "featureType": "water",
      "elementType": "labels.text.fill",
      "stylers": [{"color": "#4e6d70"}]
    }
  ]
  ''';

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    ));
    _initializeMap();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _initializeMap() async {
    setState(() => _isLoading = true);

    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      if (currentUserId == null) {
        throw Exception('Пользователь не авторизован');
      }

      _currentUser = await _firestoreService.getUserProfile(currentUserId);
      _currentLocation = await _locationService.getCurrentLocation();

      if (_currentLocation == null) {
        throw LocationException('Не удалось определить местоположение');
      }

      await _firestoreService.updateUserProfile(currentUserId, {
        'location': GeoPoint(
          _currentLocation!.latitude,
          _currentLocation!.longitude,
        ),
        'city': _currentLocation!.city,
      });

      await _loadNearbyUsers();

      setState(() {
        _isLoading = false;
      });

      _centerMapOnCurrentLocation();
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadNearbyUsers() async {
    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      if (currentUserId == null || _currentLocation == null) return;

      List<UserModel> users = await _firestoreService.getAllUsersWithLocation(currentUserId);

      // Применяем фильтры
      users = MapService.filterUsersByRadius(
        users,
        _currentLocation!.latitude,
        _currentLocation!.longitude,
        _radiusKm,
      );

      if (_showOnlineOnly) {
        users = users.where((u) => u.isOnline).toList();
      }

      if (_showVerifiedOnly) {
        users = users.where((u) => u.isVerified).toList();
      }

      setState(() {
        _nearbyUsers = users;
      });

      await _createMarkers();
    } catch (e) {
      print('Ошибка загрузки пользователей: $e');
    }
  }

  Future<void> _createMarkers() async {
    final markers = <Marker>{};

    // Маркер текущего пользователя
    if (_currentLocation != null && _currentUser != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('current_user'),
          position: LatLng(_currentLocation!.latitude, _currentLocation!.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose),
          infoWindow: InfoWindow(
            title: _currentUser!.name ?? 'Вы',
            snippet: 'Ваше местоположение',
          ),
          onTap: () => _showUserDetails(_currentUser!, isCurrentUser: true),
        ),
      );
    }

    // Маркеры других пользователей
    for (var user in _nearbyUsers) {
      if (user.location != null) {
        markers.add(
          Marker(
            markerId: MarkerId(user.uid),
            position: LatLng(user.location!.latitude, user.location!.longitude),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              user.isOnline ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueAzure,
            ),
            infoWindow: InfoWindow(
              title: user.name ?? 'Без имени',
              snippet: user.city ?? '',
            ),
            onTap: () => _showUserDetails(user),
          ),
        );
      }
    }

    setState(() {
      _markers = markers;
    });
  }

  void _showUserDetails(UserModel user, {bool isCurrentUser = false}) {
    setState(() {
      _selectedUser = user;
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final distanceKm = isCurrentUser || _currentLocation == null || user.location == null
            ? null
            : MapService.calculateDistance(
                _currentLocation!.latitude,
                _currentLocation!.longitude,
                user.location!.latitude,
                user.location!.longitude,
              );

        return MapUserCard(
          user: user,
          distanceKm: distanceKm,
          isCurrentUser: isCurrentUser,
          onProfileTap: () {
            Navigator.pop(context);
          },
          onMessageTap: () {
            Navigator.pop(context);
          },
          onLikeTap: () async {
            final currentUserId = FirebaseAuth.instance.currentUser?.uid;
            if (currentUserId != null) {
              await _firestoreService.sendLikeRequest(currentUserId, user.uid);
              if (mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Запрос отправлен!'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            }
          },
        );
      },
    );
  }

  void _toggleUsersList() {
    setState(() {
      _showUsersList = !_showUsersList;
    });
    if (_showUsersList) {
      _animationController.forward();
    } else {
      _animationController.reverse();
    }
  }

  void _showFiltersDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Фильтры поиска',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                
                // Радиус поиска
                Text(
                  'Радиус поиска: ${_radiusKm.round()} км',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Slider(
                  value: _radiusKm,
                  min: 1,
                  max: 100,
                  divisions: 99,
                  activeColor: hexToColor('#FF0D45'),
                  label: '${_radiusKm.round()} км',
                  onChanged: (value) {
                    setModalState(() {
                      _radiusKm = value;
                    });
                  },
                ),
                
                const SizedBox(height: 16),
                
                // Только онлайн
                SwitchListTile(
                  title: const Text('Только онлайн'),
                  value: _showOnlineOnly,
                  activeColor: hexToColor('#FF0D45'),
                  onChanged: (value) {
                    setModalState(() {
                      _showOnlineOnly = value;
                    });
                  },
                ),
                
                // Только верифицированные
                SwitchListTile(
                  title: const Text('Только верифицированные'),
                  value: _showVerifiedOnly,
                  activeColor: hexToColor('#FF0D4A5'),
                  onChanged: (value) {
                    setModalState(() {
                      _showVerifiedOnly = value;
                    });
                  },
                ),
                
                const SizedBox(height: 24),
                
                // Кнопка применить
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _loadNearbyUsers();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: hexToColor('#FF0D45'),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Применить',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _centerMapOnCurrentLocation() async {
    if (_currentLocation == null) return;

    final controller = await _mapController.future;
    controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(
            _currentLocation!.latitude,
            _currentLocation!.longitude,
          ),
          zoom: 12,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                hexToColor('#FF0D45').withOpacity(0.1),
                hexToColor('#99082A').withOpacity(0.1),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        hexToColor('#FF0D45'),
                        hexToColor('#99082A'),
                      ],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Загрузка карты...',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ищем пользователей рядом',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        body: _buildErrorView(),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          // Карта
          GoogleMap(
            onMapCreated: (controller) {
              _mapController.complete(controller);
              controller.setMapStyle(_darkMapStyle);
            },
            initialCameraPosition: CameraPosition(
              target: _currentLocation != null
                  ? LatLng(_currentLocation!.latitude, _currentLocation!.longitude)
                  : const LatLng(51.1694, 71.4491),
              zoom: _currentZoom,
            ),
            markers: _markers,
            myLocationEnabled: false,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            onCameraMove: (position) {
              _currentZoom = position.zoom;
            },
          ),

          // Верхняя панель
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildTopButton(
                    icon: Icons.arrow_back,
                    onTap: () => Navigator.pop(context),
                  ),
                  Row(
                    children: [
                      _buildTopButton(
                        icon: Icons.filter_list,
                        onTap: _showFiltersDialog,
                      ),
                      const SizedBox(width: 8),
                      _buildTopButton(
                        icon: Icons.my_location,
                        onTap: _centerMapOnCurrentLocation,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Информационная панель
          Positioned(
            bottom: 20,
            left: 20,
            right: 20,
            child: _buildInfoPanel(),
          ),

          // Список пользователей
          if (_showUsersList) _buildUsersList(),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            hexToColor('#FF0D45').withOpacity(0.1),
            hexToColor('#99082A').withOpacity(0.1),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline,
                  size: 60,
                  color: Colors.red[400],
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Ошибка загрузки карты',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: _initializeMap,
                icon: const Icon(Icons.refresh),
                label: const Text('Попробовать снова'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: hexToColor('#FF0D45'),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      elevation: 8,
      shadowColor: Colors.black.withOpacity(0.2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: Icon(icon, color: Colors.black87),
        ),
      ),
    );
  }

  Widget _buildInfoPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      hexToColor('#FF0D45'),
                      hexToColor('#99082A'),
                    ],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.people,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Найдено пользователей',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_nearbyUsers.length}',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _loadNearbyUsers,
                icon: const Icon(Icons.refresh),
                color: hexToColor('#FF0D45'),
                iconSize: 28,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _toggleUsersList,
              icon: Icon(_showUsersList ? Icons.map : Icons.list),
              label: Text(_showUsersList ? 'Показать карту' : 'Показать список'),
              style: ElevatedButton.styleFrom(
                backgroundColor: hexToColor('#FF0D45'),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- НАЧАЛО ВОССТАНОВЛЕННОГО КОДА ---
  Widget _buildUsersList() {
    return SlideTransition(
      position: _slideAnimation,
      child: Container(
        color: Colors.white,
        child: SafeArea(
          child: Column(
            children: [
              // Заголовок списка
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Пользователи рядом',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed: _toggleUsersList,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              
              // Список пользователей
              Expanded(
                child: _nearbyUsers.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.person_off,
                              size: 64,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Нет пользователей рядом',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _nearbyUsers.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final user = _nearbyUsers[index];
                          final distanceKm = _currentLocation != null && user.location != null
                              ? MapService.calculateDistance(
                                  _currentLocation!.latitude,
                                  _currentLocation!.longitude,
                                  user.location!.latitude,
                                  user.location!.longitude,
                                )
                              : null;

                          return CompactMapUserCard(
                            user: user,
                            distanceKm: distanceKm,
                            onTap: () {
                              _toggleUsersList(); // Скрываем список
                              _centerMapAndShowDetails(user); // Центрируем карту и показываем детали
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Новый вспомогательный метод для лучшей логики
  Future<void> _centerMapAndShowDetails(UserModel user) async {
    if (user.location == null) return;

    final controller = await _mapController.future;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(user.location!.latitude, user.location!.longitude),
          zoom: 14, // Немного приближаем для фокуса
        ),
      ),
    );
    
    // Небольшая задержка, чтобы пользователь увидел анимацию карты
    await Future.delayed(const Duration(milliseconds: 300));

    _showUserDetails(user);
  }
}