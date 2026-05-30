
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConfig {
  /// Здесь вписывайте IP компьютера в LAN если тестируете с реального телефона.
  /// Например: 'http://192.168.1.42:5000'
  static const String _manualOverride = '';

  /// Базовый URL Python-сервиса верификации.
  /// Если задан _manualOverride — используется он.
  /// Иначе берётся значение по платформе.
  static String get baseUrl {
    if (_manualOverride.isNotEmpty) return _manualOverride;
    if (kIsWeb) return 'http://localhost:5000';
    if (Platform.isAndroid) return 'http://10.0.2.2:5000';
    return 'http://localhost:5000';
  }

  static Uri sendCodeUri() => Uri.parse('$baseUrl/api/send-verification-code');
  static Uri verifyCodeUri() => Uri.parse('$baseUrl/api/verify-code');
  static Uri healthUri() => Uri.parse('$baseUrl/api/health');
  static Uri newDeviceUri() => Uri.parse('$baseUrl/api/notify-new-device');
}
