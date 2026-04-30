
import 'package:flutter/foundation.dart';

class AppLogger {
  AppLogger._();

  static void d(String tag, String message) {
    if (kDebugMode) debugPrint('🟦 [$tag] $message');
  }

  static void i(String tag, String message) {
    if (kDebugMode) debugPrint('🟩 [$tag] $message');
  }

  static void w(String tag, String message) {
    if (kDebugMode) debugPrint('🟨 [$tag] $message');
  }

  static void e(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    debugPrint('🟥 [$tag] $message');
    if (error != null) debugPrint('   ↳ error: $error');
    if (stackTrace != null) debugPrint('   ↳ stack : $stackTrace');
  }
}
