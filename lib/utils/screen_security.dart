import 'package:flutter/foundation.dart';
import 'package:flutter_windowmanager_plus/flutter_windowmanager_plus.dart';

/// Защита чувствительных экранов от скриншотов и записи экрана.
///
/// На Android выставляет FLAG_SECURE — система запрещает скриншоты и
/// показывает чёрный кадр в записи экрана и превью приложения. На остальных
/// платформах вызовы безопасно игнорируются.
class ScreenSecurity {
  ScreenSecurity._();

  static Future<void> enable() async {
    if (kIsWeb) return;
    try {
      await FlutterWindowManagerPlus.addFlags(FlutterWindowManagerPlus.FLAG_SECURE);
    } catch (_) {
      // iOS / desktop / нет плагина — игнорируем.
    }
  }

  static Future<void> disable() async {
    if (kIsWeb) return;
    try {
      await FlutterWindowManagerPlus.clearFlags(FlutterWindowManagerPlus.FLAG_SECURE);
    } catch (_) {}
  }
}
