import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:dating_app/utils/app_logger.dart';

/// Управляет жизненным циклом Firebase ID Token (это JWT, RFC 7519).
///
/// Firebase сам выдаёт токен сроком на 1 час, но для диплома/безопасности
/// мы принудительно обновляем его каждые 15 минут, пока пользователь в сети,
/// и полностью гасим при выходе из аккаунта.
///
/// Использование:
///   TokenService.instance.start();   // после входа
///   TokenService.instance.stop();    // перед signOut
class TokenService {
  TokenService._();
  static final TokenService instance = TokenService._();

  static const String _tag = 'TokenService';

  /// Как часто принудительно обновлять JWT.
  static const Duration refreshInterval = Duration(minutes: 15);

  Timer? _timer;
  String? _cachedToken;

  /// Текущий закэшированный JWT (null после выхода).
  String? get currentToken => _cachedToken;

  bool get isRunning => _timer != null;

  /// Запускает периодический рефреш. Безопасно вызывать повторно —
  /// повторный вызов сбрасывает предыдущий таймер.
  Future<void> start() async {
    stop();

    // Сразу получаем свежий токен, дальше — по таймеру.
    await _refresh(force: false);

    _timer = Timer.periodic(refreshInterval, (_) {
      _refresh(force: true);
    });
    AppLogger.i(_tag, 'token auto-refresh started (every ${refreshInterval.inMinutes} min)');
  }

  /// Останавливает таймер и стирает закэшированный токен.
  /// Сам Firebase инвалидирует токен на signOut — здесь мы лишь
  /// гарантированно убираем нашу копию и прекращаем обновления.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _cachedToken = null;
    AppLogger.i(_tag, 'token auto-refresh stopped, cached token cleared');
  }

  /// Принудительно обновить токен прямо сейчас (например, перед важным запросом).
  Future<String?> refreshNow() => _refresh(force: true);

  Future<String?> _refresh({required bool force}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _cachedToken = null;
      return null;
    }
    try {
      // force:true заставляет SDK сходить за новым JWT по Refresh Token,
      // даже если текущий ещё не истёк.
      final token = await user.getIdToken(force);
      _cachedToken = token;
      AppLogger.i(_tag, 'ID token refreshed (force=$force)');
      return token;
    } catch (e, st) {
      AppLogger.w(_tag, 'token refresh failed: $e');
      AppLogger.e(_tag, 'token refresh error', error: e, stackTrace: st);
      return _cachedToken;
    }
  }
}
