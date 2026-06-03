
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConfig {
  /// Здесь вписывайте IP компьютера в LAN если тестируете с реального телефона.
  /// Например: 'http://192.168.1.42:5000'
  static const String _manualOverride = '';

  /// true только если задан реальный адрес бэкенда (_manualOverride).
  /// Используется для необязательных best-effort вызовов (например, письмо
  /// о новом входе), чтобы не дёргать несуществующий localhost в проде.
  static bool get isConfigured => _manualOverride.isNotEmpty;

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
  static Uri verifyResetCodeUri() => Uri.parse('$baseUrl/api/verify-reset-code');
  static Uri resetPasswordUri() => Uri.parse('$baseUrl/api/reset-password');
  static Uri healthUri() => Uri.parse('$baseUrl/api/health');
  static Uri newDeviceUri() => Uri.parse('$baseUrl/api/notify-new-device');

  /// Приём оплаты подписки (квитанция уходит на почту с бэкенда).
  static Uri payUri() => Uri.parse('$baseUrl/api/pay');

  /// Просмотр квитанции по номеру заказа.
  static Uri receiptUri(String orderId) =>
      Uri.parse('$baseUrl/api/receipt/$orderId');
}
