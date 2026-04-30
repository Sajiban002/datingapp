
import 'dart:convert';

import 'package:dating_app/config/lastfm_config.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:http/http.dart' as http;

class LastfmService {
  LastfmService._();
  static const _tag = 'LastfmService';

  static Future<List<FavoriteAlbum>> search(
    String query, {
    int limit = 20,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    if (!LastfmConfig.hasKey) {
      return _demoResults(q);
    }

    final uri = Uri.parse(LastfmConfig.apiBase).replace(queryParameters: {
      'method': 'album.search',
      'album': q,
      'api_key': LastfmConfig.apiKey,
      'format': 'json',
      'limit': '$limit',
    });

    try {
      final resp = await http
          .get(uri, headers: {'User-Agent': 'SparkDating/1.0'})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        AppLogger.w(_tag, 'HTTP ${resp.statusCode}: ${resp.body}');
        return [];
      }
      final body = json.decode(resp.body) as Map<String, dynamic>;
      final results = body['results'] as Map<String, dynamic>?;
      final matches = results?['albummatches'] as Map<String, dynamic>?;
      final albums = matches?['album'];
      if (albums is! List) return [];
      return albums
          .whereType<Map<String, dynamic>>()
          .map(_parseAlbum)
          .where((a) => a.name.isNotEmpty && a.artist.isNotEmpty)
          .toList();
    } catch (e, st) {
      AppLogger.e(_tag, 'search failed', error: e, stackTrace: st);
      return [];
    }
  }

  static FavoriteAlbum _parseAlbum(Map<String, dynamic> m) {
    String? pickImage(dynamic imgField) {
      if (imgField is! List) return null;
      const order = ['extralarge', 'large', 'medium', 'small'];
      for (final size in order) {
        for (final item in imgField) {
          if (item is Map &&
              item['size'] == size &&
              (item['#text'] as String?)?.isNotEmpty == true) {
            return item['#text'] as String;
          }
        }
      }
      return null;
    }

    return FavoriteAlbum(
      name: (m['name'] ?? '') as String,
      artist: (m['artist'] ?? '') as String,
      imageUrl: pickImage(m['image']),
      mbid: (m['mbid'] as String?)?.isNotEmpty == true
          ? m['mbid'] as String
          : null,
      url: m['url'] as String?,
    );
  }

  static List<FavoriteAlbum> _demoResults(String query) {
    const demo = <FavoriteAlbum>[
      FavoriteAlbum(
        name: 'Currents',
        artist: 'Tame Impala',
        imageUrl: null,
        url: 'https://www.last.fm/music/Tame+Impala/Currents',
      ),
      FavoriteAlbum(
        name: 'Random Access Memories',
        artist: 'Daft Punk',
        imageUrl: null,
      ),
      FavoriteAlbum(
        name: 'Blonde',
        artist: 'Frank Ocean',
        imageUrl: null,
      ),
      FavoriteAlbum(
        name: 'Midnights',
        artist: 'Taylor Swift',
        imageUrl: null,
      ),
      FavoriteAlbum(
        name: 'Звёзды и боль',
        artist: 'Скриптонит',
        imageUrl: null,
      ),
      FavoriteAlbum(
        name: 'Горгород',
        artist: 'Оксимирон',
        imageUrl: null,
      ),
    ];
    final q = query.toLowerCase();
    return demo
        .where((a) =>
            a.name.toLowerCase().contains(q) ||
            a.artist.toLowerCase().contains(q))
        .toList();
  }
}
