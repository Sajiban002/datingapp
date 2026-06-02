
import 'package:flutter/foundation.dart' show kIsWeb;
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
      if (kIsWeb) return true;
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  Future<LocationPermissionResult> requestPermission() async {
    try {
      if (kIsWeb) {
        return LocationPermissionResult.granted;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return LocationPermissionResult.serviceDisabled;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return LocationPermissionResult.denied;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        return LocationPermissionResult.deniedForever;
      }
      return LocationPermissionResult.granted;
    } catch (_) {
      return LocationPermissionResult.error;
    }
  }

  Future<LocationData?> getCurrentLocation() async {
    try {
      final permissionResult = await requestPermission();
      if (permissionResult != LocationPermissionResult.granted) {
        throw LocationException(permissionResult.message);
      }

      final Position position;
      if (kIsWeb) {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
        ).timeout(
          const Duration(seconds: 15),
          onTimeout: () =>
              throw LocationException('Время ожидания геолокации истекло'),
        );
      } else {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
      }

      var city = 'Неизвестно';
      var country = 'Казахстан';
      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(
          const Duration(seconds: 10),
          onTimeout: () => <Placemark>[],
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          city = p.locality ??
              p.subAdministrativeArea ??
              p.administrativeArea ??
              'Неизвестно';
          country = p.country ?? 'Казахстан';
        }
      } catch (_) {}

      return LocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        city: city,
        country: country,
      );
    } catch (e) {
      if (e is LocationException) rethrow;
      // На вебе отказ в доступе приходит как «User denied Geolocation».
      final msg = e.toString().toLowerCase();
      if (msg.contains('denied') || msg.contains('permission')) {
        throw LocationException(LocationPermissionResult.denied.message);
      }
      throw LocationException('Не удалось определить местоположение');
    }
  }

  Future<LocationData?> getLocationFromCoordinates(
      double latitude, double longitude) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      var city = 'Неизвестно';
      var country = 'Казахстан';
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        city = p.locality ??
            p.subAdministrativeArea ??
            p.administrativeArea ??
            'Неизвестно';
        country = p.country ?? 'Казахстан';
      }
      return LocationData(
        latitude: latitude,
        longitude: longitude,
        city: city,
        country: country,
      );
    } catch (_) {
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