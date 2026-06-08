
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

  /// Догружает жанры/теги альбома через `album.getInfo` и возвращает копию
  /// [album] с заполненным полем `genres`. Лучшие до [limit] тегов, в нижнем
  /// регистре. Ошибки/таймауты не критичны — вернётся исходный альбом.
  static Future<FavoriteAlbum> enrichWithGenres(
    FavoriteAlbum album, {
    int limit = 4,
  }) async {
    if (album.genres.isNotEmpty) return album;
    final genres = await fetchGenres(
      artist: album.artist,
      album: album.name,
      mbid: album.mbid,
      limit: limit,
    );
    if (genres.isEmpty) return album;
    return album.copyWith(genres: genres);
  }

  /// Список жанров/тегов альбома (lowercase). Пусто, если ключа нет или ошибка.
  static Future<List<String>> fetchGenres({
    required String artist,
    required String album,
    String? mbid,
    int limit = 4,
  }) async {
    if (!LastfmConfig.hasKey) return _demoGenres(artist, album);
    if (artist.trim().isEmpty || album.trim().isEmpty) return const [];

    final uri = Uri.parse(LastfmConfig.apiBase).replace(queryParameters: {
      'method': 'album.getinfo',
      'api_key': LastfmConfig.apiKey,
      'artist': artist,
      'album': album,
      if (mbid != null && mbid.isNotEmpty) 'mbid': mbid,
      'autocorrect': '1',
      'format': 'json',
    });

    try {
      final resp = await http
          .get(uri, headers: {'User-Agent': 'SparkDating/1.0'})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return const [];
      final body = json.decode(resp.body) as Map<String, dynamic>;
      final tags = body['album']?['tags'];
      final list = tags is Map ? tags['tag'] : null;
      if (list is! List) return const [];
      final out = <String>[];
      for (final t in list) {
        final name = (t is Map ? t['name'] : null)?.toString().toLowerCase().trim();
        if (name != null && name.isNotEmpty && !out.contains(name)) {
          out.add(name);
        }
        if (out.length >= limit) break;
      }
      return out;
    } catch (e, st) {
      AppLogger.e(_tag, 'fetchGenres failed', error: e, stackTrace: st);
      return const [];
    }
  }

  static List<String> _demoGenres(String artist, String album) {
    final key = '${artist.toLowerCase()} ${album.toLowerCase()}';
    if (key.contains('tame impala') || key.contains('daft punk')) {
      return const ['psychedelic', 'electronic'];
    }
    if (key.contains('frank ocean')) return const ['r&b', 'soul'];
    if (key.contains('taylor swift')) return const ['pop'];
    if (key.contains('скриптонит') || key.contains('оксимирон')) {
      return const ['hip-hop', 'rap'];
    }
    return const [];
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
