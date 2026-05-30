import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dating_app/config/vision_config.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:http/http.dart' as http;

/// Результат модерации изображения.
class ModerationResult {
  ModerationResult({required this.allowed, this.category, this.reason});

  final bool allowed;

  /// Что именно нарушено: 'adult' / 'racy' / 'violence' / 'medical'.
  final String? category;
  final String? reason;

  static ModerationResult ok() => ModerationResult(allowed: true);
}

/// Модерация изображений (аватар, шапка, альбом) через Google Cloud Vision
/// SafeSearch Detection. Блокирует порнографию, откровенный и жестокий контент
/// ещё до загрузки в хранилище.
class ImageModerationService {
  ImageModerationService._();
  static final ImageModerationService instance = ImageModerationService._();

  static const _tag = 'ImageModeration';

  /// Порядок уверенности SafeSearch.
  static const _order = {
    'UNKNOWN': 0,
    'VERY_UNLIKELY': 1,
    'UNLIKELY': 2,
    'POSSIBLE': 3,
    'LIKELY': 4,
    'VERY_LIKELY': 5,
  };

  int _level(String? v) => _order[v] ?? 0;

  /// Проверяет изображение ([File] или [Uint8List]).
  /// Если ключ Cloud Vision не настроен — пропускаем (allowed: true),
  /// чтобы приложение работало и без модерации.
  Future<ModerationResult> check(dynamic image) async {
    if (!VisionConfig.isConfigured) return ModerationResult.ok();
    try {
      final Uint8List bytes = image is File
          ? await image.readAsBytes()
          : (image as Uint8List);
      final content = base64Encode(bytes);

      final body = jsonEncode({
        'requests': [
          {
            'image': {'content': content},
            'features': [
              {'type': 'SAFE_SEARCH_DETECTION'},
            ],
          }
        ]
      });

      final resp = await http.post(
        VisionConfig.annotateUri(),
        headers: const {'Content-Type': 'application/json'},
        body: body,
      );
      if (resp.statusCode != 200) {
        AppLogger.w(_tag, 'safe-search http ${resp.statusCode}: ${resp.body}');
        return ModerationResult.ok(); // не блокируем при сбое сети
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final responses = decoded['responses'] as List?;
      if (responses == null || responses.isEmpty) return ModerationResult.ok();
      final ann =
          (responses.first as Map<String, dynamic>)['safeSearchAnnotation']
              as Map<String, dynamic>?;
      if (ann == null) return ModerationResult.ok();

      final adult = _level(ann['adult'] as String?);
      final racy = _level(ann['racy'] as String?);
      final violence = _level(ann['violence'] as String?);
      final medical = _level(ann['medical'] as String?);

      // Пороги: порнография/откровенность блокируем уже при «POSSIBLE»,
      // жестокость и медицинский шок — при «LIKELY».
      const possible = 3;
      const likely = 4;

      if (adult >= possible) {
        return ModerationResult(
            allowed: false,
            category: 'adult',
            reason: 'Откровенный/порнографический контент');
      }
      if (racy >= likely) {
        return ModerationResult(
            allowed: false,
            category: 'racy',
            reason: 'Слишком откровенное изображение');
      }
      if (violence >= likely) {
        return ModerationResult(
            allowed: false,
            category: 'violence',
            reason: 'Сцены насилия/жестокости');
      }
      if (medical >= likely) {
        return ModerationResult(
            allowed: false,
            category: 'medical',
            reason: 'Шокирующий медицинский контент');
      }
      return ModerationResult.ok();
    } catch (e) {
      AppLogger.w(_tag, 'moderation failed: $e');
      return ModerationResult.ok(); // на ошибке — не мешаем пользователю
    }
  }
}
