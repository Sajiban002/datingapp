// =============================================================================
// Конфигурация URL Python-сервиса верификации email.
// =============================================================================
//
// Сервер app.py поднимается локально на компьютере (порт 5000 по умолчанию).
// Само значение URL зависит от того, ОТКУДА бежит приложение:
//
//   • Реальный телефон в одной WiFi-сети с ПК
//       → http://<IP_компьютера_в_LAN>:5000
//         (узнать IP: на Windows `ipconfig`, на macOS/Linux `ifconfig` /
//          `ip addr`. Обычно вида 192.168.x.x или 10.0.x.x)
//
//   • Android-эмулятор (Android Studio)
//       → http://10.0.2.2:5000   (10.0.2.2 — alias эмулятора на хост-машину)
//
//   • iOS-симулятор / macOS / Web на той же машине что и сервер
//       → http://localhost:5000
//
//   • Продакшен (сервер развёрнут в облаке)
//       → https://verify.spark.app   (или ваш реальный домен)
//
// Чтобы поменять URL — отредактируйте baseUrl ниже.
// Не коммитьте в репозиторий рабочие IP-адреса.
// =============================================================================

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
}
