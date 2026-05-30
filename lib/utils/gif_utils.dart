import 'dart:typed_data';

/// Утилиты для GIF.
class GifUtils {
  GifUtils._();

  /// Считает длительность анимированного GIF в секундах, суммируя задержки
  /// всех кадров. В GIF каждый кадр предваряется Graphic Control Extension
  /// (байты 0x21 0xF9 0x04), где задержка хранится в сотых долях секунды
  /// (2 байта, little-endian) со смещением +4..+5.
  ///
  /// Если задержка кадра равна 0 (часто так у «быстрых» гифок), браузеры/вьюеры
  /// подставляют ~0.1 с — делаем так же, иначе длительность занижается.
  static double durationSeconds(Uint8List bytes) {
    // Проверяем сигнатуру GIF87a/GIF89a.
    if (bytes.length < 6 ||
        bytes[0] != 0x47 || // G
        bytes[1] != 0x49 || // I
        bytes[2] != 0x46) {
      return 0;
    }
    double totalCs = 0; // в сотых долях секунды
    for (var i = 0; i + 5 < bytes.length; i++) {
      if (bytes[i] == 0x21 && bytes[i + 1] == 0xF9 && bytes[i + 2] == 0x04) {
        var delay = bytes[i + 4] | (bytes[i + 5] << 8);
        if (delay == 0) delay = 10; // 0.1 c по умолчанию
        totalCs += delay;
      }
    }
    return totalCs / 100.0;
  }
}
