import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:dating_app/utils/app_logger.dart';


class TokenService {
  TokenService._();
  static final TokenService instance = TokenService._();

  static const String _tag = 'TokenService';

  static const Duration refreshInterval = Duration(minutes: 15);

  Timer? _timer;
  String? _cachedToken;

  String? get currentToken => _cachedToken;

  bool get isRunning => _timer != null;


  Future<void> start() async {
    stop();

    await _refresh(force: false);

    _timer = Timer.periodic(refreshInterval, (_) {
      _refresh(force: true);
    });
    AppLogger.i(_tag, 'token auto-refresh started (every ${refreshInterval.inMinutes} min)');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _cachedToken = null;
    AppLogger.i(_tag, 'token auto-refresh stopped, cached token cleared');
  }

  Future<String?> refreshNow() => _refresh(force: true);

  Future<String?> _refresh({required bool force}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _cachedToken = null;
      return null;
    }
    try {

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
