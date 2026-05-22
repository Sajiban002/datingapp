class MapConfig {
  MapConfig._();

  static const String mapboxAccessToken =
      'pk.eyJ1Ijoic2FqaWJhbiIsImEiOiJjbXA3bDV1eDAwMm9zMnNzY3hrZ3ByNGpsIn0.XglVBamPNyDjkcGS0TlEDw';

  static const String mapboxStyleDark = 'mapbox/dark-v11';
  static const String mapboxStyleLight = 'mapbox/streets-v12';
}

enum MapProvider { google, mapbox }
