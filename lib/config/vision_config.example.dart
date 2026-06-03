
class VisionConfig {
  VisionConfig._();

  static const String apiKey = 'YOUR_GOOGLE_CLOUD_VISION_API_KEY';

  static bool get isConfigured =>
      apiKey.isNotEmpty && !apiKey.startsWith('YOUR_');

  static Uri annotateUri() => Uri.parse(
      'https://vision.googleapis.com/v1/images:annotate?key=$apiKey');
}
