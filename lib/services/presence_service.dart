import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';

/// Presence-система: честный статус «в сети».
///
/// Пока приложение на переднем плане, каждые 45 секунд обновляет в документе
/// пользователя `isOnline: true` и `lastActive`. При сворачивании/закрытии
/// ставит `isOnline: false`. Даже если процесс убили без сброса флага,
/// устаревший `lastActive` (см. UserModel.isOnlineNow, окно 2 минуты) всё
/// равно покажет «офлайн». Так статус не залипает.
class PresenceService with WidgetsBindingObserver {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  static const String _tag = 'PresenceService';
  static const Duration _heartbeat = Duration(seconds: 25);

  Timer? _timer;
  bool _started = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Запустить после входа. Повторные вызовы безопасны.
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _setOnline();
    _timer = Timer.periodic(_heartbeat, (_) => _setOnline());
    AppLogger.i(_tag, 'presence started');
  }

  /// Остановить перед выходом: гасит таймер и ставит офлайн.
  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
    await _setOffline();
    AppLogger.i(_tag, 'presence stopped');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started) return;
    if (state == AppLifecycleState.resumed) {
      _setOnline();
      _timer ??= Timer.periodic(_heartbeat, (_) => _setOnline());
    } else {
      // paused / inactive / detached / hidden — считаем офлайн.
      _timer?.cancel();
      _timer = null;
      _setOffline();
    }
  }

  // ВАЖНО: используем update(), а не set(merge) — иначе heartbeat
  // воскрешал бы удалённый документ (например, у админов, чей users/{uid}
  // намеренно стирается при входе в админ-панель). Если документа нет,
  // update просто упадёт и будет тихо проигнорирован.
  Future<void> _setOnline() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _db.collection('users').doc(uid).update({
        'isOnline': true,
        'lastActive': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      AppLogger.w(_tag, 'setOnline failed: $e');
    }
  }

  Future<void> _setOffline() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _db.collection('users').doc(uid).update({
        'isOnline': false,
        'lastActive': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      AppLogger.w(_tag, 'setOffline failed: $e');
    }
  }
}
