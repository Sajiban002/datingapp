
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:geolocator/geolocator.dart';

class MapService {
  static const String _tag = 'MapService';
  static const double _earthRadiusKm = 6371.0;

  static double calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));

    return _earthRadiusKm * c;
  }

  static double _toRadians(double degrees) {
    return degrees * math.pi / 180;
  }

  static List<UserModel> filterUsersByRadius(
    List<UserModel> users,
    double centerLat,
    double centerLon,
    double radiusKm,
  ) {
    return users.where((user) {
      if (user.location == null) return false;

      final distance = calculateDistance(
        centerLat,
        centerLon,
        user.location!.latitude,
        user.location!.longitude,
      );

      return distance <= radiusKm;
    }).toList();
  }

  static List<MapEntry<UserModel, double>> sortUsersByDistance(
    List<UserModel> users,
    double centerLat,
    double centerLon,
  ) {
    final usersWithDistance = users
        .where((user) => user.location != null)
        .map((user) {
      final distance = calculateDistance(
        centerLat,
        centerLon,
        user.location!.latitude,
        user.location!.longitude,
      );
      return MapEntry(user, distance);
    }).toList();

    usersWithDistance.sort((a, b) => a.value.compareTo(b.value));
    return usersWithDistance;
  }

  static String formatDistance(double distanceKm) {
    if (distanceKm < 1) {
      return '${(distanceKm * 1000).round()} м';
    } else if (distanceKm < 10) {
      return '${distanceKm.toStringAsFixed(1)} км';
    } else {
      return '${distanceKm.round()} км';
    }
  }

  static Future<Position?> getCurrentPosition() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        AppLogger.w(_tag, 'Службы геолокации отключены');
        return null;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          AppLogger.w(_tag, 'Разрешение на геолокацию отклонено');
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        AppLogger.w(_tag, 'Разрешение на геолокацию отклонено навсегда');
        return null;
      }

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
    } catch (e) {
      AppLogger.e(_tag, 'getCurrentPosition failed', error: e);
      return null;
    }
  }

  static MapBounds calculateMapBounds(List<UserModel> users) {
    if (users.isEmpty) {
      return MapBounds(
        north: 51.1694,
        south: 51.1694,
        east: 71.4491,
        west: 71.4491,
      );
    }

    double minLat = 90;
    double maxLat = -90;
    double minLon = 180;
    double maxLon = -180;

    for (var user in users) {
      if (user.location != null) {
        final lat = user.location!.latitude;
        final lon = user.location!.longitude;

        if (lat < minLat) minLat = lat;
        if (lat > maxLat) maxLat = lat;
        if (lon < minLon) minLon = lon;
        if (lon > maxLon) maxLon = lon;
      }
    }

    const padding = 0.01;
    return MapBounds(
      north: maxLat + padding,
      south: minLat - padding,
      east: maxLon + padding,
      west: minLon - padding,
    );
  }

  static bool isInBounds(
    double lat,
    double lon,
    MapBounds bounds,
  ) {
    return lat >= bounds.south &&
        lat <= bounds.north &&
        lon >= bounds.west &&
        lon <= bounds.east;
  }

  static List<MapCluster> clusterMarkers(
    List<UserModel> users,
    double zoomLevel,
  ) {
    final clusterDistance = _getClusterDistance(zoomLevel);
    final clusters = <MapCluster>[];
    final processedUsers = <String>{};

    for (var user in users) {
      if (user.location == null || processedUsers.contains(user.uid)) {
        continue;
      }

      final cluster = MapCluster(
        centerLat: user.location!.latitude,
        centerLon: user.location!.longitude,
        users: [user],
      );

      processedUsers.add(user.uid);

      for (var otherUser in users) {
        if (otherUser.location == null ||
            processedUsers.contains(otherUser.uid)) {
          continue;
        }

        final distance = calculateDistance(
          user.location!.latitude,
          user.location!.longitude,
          otherUser.location!.latitude,
          otherUser.location!.longitude,
        );

        if (distance <= clusterDistance) {
          cluster.users.add(otherUser);
          processedUsers.add(otherUser.uid);
        }
      }

      clusters.add(cluster);
    }

    return clusters;
  }

  static double _getClusterDistance(double zoomLevel) {
    if (zoomLevel >= 15) return 0.1; 
    if (zoomLevel >= 12) return 0.5; 
    if (zoomLevel >= 10) return 1.0; 
    return 2.0; 
  }

  static String geoPointToString(GeoPoint geoPoint) {
    return '${geoPoint.latitude.toStringAsFixed(6)}, ${geoPoint.longitude.toStringAsFixed(6)}';
  }

  static GeoPoint createGeoPoint(double latitude, double longitude) {
    return GeoPoint(latitude, longitude);
  }
}

class MapBounds {
  final double north;
  final double south;
  final double east;
  final double west;

  MapBounds({
    required this.north,
    required this.south,
    required this.east,
    required this.west,
  });

  double get centerLat => (north + south) / 2;
  double get centerLon => (east + west) / 2;
}

class MapCluster {
  final double centerLat;
  final double centerLon;
  final List<UserModel> users;

  MapCluster({
    required this.centerLat,
    required this.centerLon,
    required this.users,
  });

  int get count => users.length;
  bool get isSingleUser => users.length == 1;
  UserModel? get singleUser => isSingleUser ? users.first : null;
}