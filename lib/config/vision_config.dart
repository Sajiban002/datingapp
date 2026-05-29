/// Конфигурация Google Cloud Vision API.
///
/// Используется в [DocumentVerificationService] для распознавания текста
/// (OCR) на документе и для подсчёта лиц на селфи.
///
/// Как получить ключ:
///  1. https://console.cloud.google.com → создайте/выберите проект.
///  2. APIs & Services → Library → включите «Cloud Vision API».
///  3. APIs & Services → Credentials → Create credentials → API key.
///  4. (рекомендуется) ограничьте ключ только Cloud Vision API.
///  5. Вставьте ключ в [apiKey] ниже.
class VisionConfig {
  VisionConfig._();

  /// Ключ Cloud Vision API. Замените заглушку на реальный ключ.
  static const String apiKey = 'YOUR_GOOGLE_CLOUD_VISION_API_KEY';

  /// Настроен ли ключ (не пустой и не заглушка).
  static bool get isConfigured =>
      apiKey.isNotEmpty && !apiKey.startsWith('YOUR_');

  /// Endpoint аннотации изображений.
  static Uri annotateUri() => Uri.parse(
      'https://vision.googleapis.com/v1/images:annotate?key=$apiKey');
}
