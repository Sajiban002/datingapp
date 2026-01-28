// lib/services/location_service.dart

import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class LocationData {
  final double latitude;
  final double longitude;
  final String city;
  final String country;
  final String formattedLocation;

  LocationData({
    required this.latitude,
    required this.longitude,
    required this.city,
    required this.country,
  }) : formattedLocation = '${latitude.toStringAsFixed(7)}° ${latitude >= 0 ? 'N' : 'S'}, '
            '${longitude.toStringAsFixed(7)}° ${longitude >= 0 ? 'E' : 'W'}';

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'city': city,
      'country': country,
      'formattedLocation': formattedLocation,
    };
  }

  @override
  String toString() => formattedLocation;
}

class LocationService {
  Future<bool> isLocationServiceEnabled() async {
    try {
      if (kIsWeb) {
        return true;
      }
      return await Geolocator.isLocationServiceEnabled();
    } catch (e) {
      debugPrint('❌ Error checking location service: $e');
      return false;
    }
  }

  Future<LocationPermissionResult> requestPermission() async {
    try {
      if (kIsWeb) {
        return LocationPermissionResult.granted;
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('⚠️ Location services disabled');
        return LocationPermissionResult.serviceDisabled;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      debugPrint('📍 Current permission: $permission');
      
      if (permission == LocationPermission.denied) {
        debugPrint('🔔 Requesting permission...');
        permission = await Geolocator.requestPermission();
        debugPrint('📍 Permission result: $permission');
        
        if (permission == LocationPermission.denied) {
          return LocationPermissionResult.denied;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return LocationPermissionResult.deniedForever;
      }

      return LocationPermissionResult.granted;
    } catch (e) {
      debugPrint('❌ Error requesting permission: $e');
      return LocationPermissionResult.error;
    }
  }

  Future<LocationData?> getCurrentLocation() async {
    try {
      debugPrint('🌍 Getting current location...');
      
      final permissionResult = await requestPermission();
      if (permissionResult != LocationPermissionResult.granted) {
        throw LocationException(permissionResult.message);
      }

      Position position;
      
      if (kIsWeb) {
        debugPrint('🌐 Getting location for WEB...');
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
        ).timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            debugPrint('⏱️ Location timeout on web');
            throw LocationException('Время ожидания геолокации истекло');
          },
        );
      } else {
        debugPrint('📱 Getting location for MOBILE...');
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
      }

      debugPrint('✅ Position obtained: ${position.latitude}, ${position.longitude}');

      String city = 'Астана';
      String country = 'Казахстан';

      try {
        debugPrint('🏙️ Getting address from coordinates...');
        
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            debugPrint('⏱️ Geocoding timeout');
            return <Placemark>[];
          },
        );

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          debugPrint('📍 Placemark: ${place.toJson()}');
          
          city = place.locality ?? 
                 place.subAdministrativeArea ?? 
                 place.administrativeArea ?? 
                 'Неизвестно';
          country = place.country ?? 'Казахстан';
          
          debugPrint('🏙️ City: $city, Country: $country');
        } else {
          debugPrint('⚠️ No placemarks found');
        }
      } catch (e) {
        debugPrint('⚠️ Geocoding error (using coordinates only): $e');
      }

      final locationData = LocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        city: city,
        country: country,
      );

      debugPrint('✅ Location data created: ${locationData.toString()}');
      return locationData;
      
    } catch (e) {
      debugPrint('❌ Error getting location: $e');
      if (e is LocationException) {
        rethrow;
      }
      throw LocationException('Не удалось определить местоположение: ${e.toString()}');
    }
  }

  Future<LocationData?> getLocationFromCoordinates(double latitude, double longitude) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      
      String city = 'Неизвестно';
      String country = 'Казахстан';

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        city = place.locality ?? 
               place.subAdministrativeArea ?? 
               place.administrativeArea ?? 
               'Неизвестно';
        country = place.country ?? 'Казахстан';
      }

      return LocationData(
        latitude: latitude,
        longitude: longitude,
        city: city,
        country: country,
      );
    } catch (e) {
      debugPrint('❌ Error getting location from coordinates: $e');
      return null;
    }
  }

  bool isValidCoordinates(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    return latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180;
  }
}

enum LocationPermissionResult {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
  error;

  String get message {
    switch (this) {
      case LocationPermissionResult.granted:
        return 'Разрешение получено';
      case LocationPermissionResult.denied:
        return 'Разрешение на геолокацию отклонено';
      case LocationPermissionResult.deniedForever:
        return 'Разрешение на геолокацию отклонено навсегда. Включите в настройках.';
      case LocationPermissionResult.serviceDisabled:
        return 'Службы геолокации отключены. Включите GPS в настройках.';
      case LocationPermissionResult.error:
        return 'Ошибка при запросе разрешения';
    }
  }
}

class LocationException implements Exception {
  final String message;
  LocationException(this.message);

  @override
  String toString() => message;
}

void debugPrint(String message) {
  if (kDebugMode) {
    print(message);
  }
}