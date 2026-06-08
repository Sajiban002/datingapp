import 'dart:typed_data';

/// Единые ограничения на загружаемые медиа — чтобы все аватарки, фото и GIF
/// были «одного качества» и нельзя было залить, например, фото на 100 МБ.
class MediaLimits {
  MediaLimits._();

  /// Максимальная сторона изображения после нормализации (пиксели).
  static const int maxImageDimension = 1280;

  /// Единое качество JPEG для всех обычных изображений.
  static const int jpegQuality = 82;

  /// Предельный размер GIF (анимацию не пережимаем, поэтому только лимит).
  static const int maxGifBytes = 8 * 1024 * 1024; // 8 МБ

  /// Жёсткий предохранитель на любой файл, который не удалось пережать.
  static const int maxUploadBytes = 15 * 1024 * 1024; // 15 МБ

  /// Сигнатура GIF (GIF87a/GIF89a).
  static bool isGif(Uint8List b) =>
      b.length > 3 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46;

  /// Размер в мегабайтах с одним знаком — для сообщений пользователю.
  static String mb(int bytes) => (bytes / 1024 / 1024).toStringAsFixed(1);
}
