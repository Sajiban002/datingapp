class MapConfig {
  MapConfig._();

  static const String mapboxAccessToken =
      'YOUR_MAPBOX_ACCESS_TOKEN';

  static const String mapboxStyleDark = 'mapbox/dark-v11';
  static const String mapboxStyleLight = 'mapbox/streets-v12';
}

enum MapProvider { google, mapbox }
