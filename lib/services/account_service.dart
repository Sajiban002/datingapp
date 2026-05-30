import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Управление аккаунтом: экспорт данных и удаление (GDPR / приватность).
class AccountService {
  AccountService({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  static const String _tag = 'AccountService';
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final StorageService _storage = StorageService();

  /// Собирает данные пользователя в читаемый JSON (право на экспорт данных).
  Future<String> exportData(String uid) async {
    final out = <String, dynamic>{
      'exportedAt': DateTime.now().toIso8601String(),
      'uid': uid,
    };
    try {
      final userDoc = await _db.collection('users').doc(uid).get();
      out['profile'] = _clean(userDoc.data());

      final friends = await _db
          .collection('users')
          .doc(uid)
          .collection('friends')
          .get();
      out['friends'] = friends.docs.map((d) => d.id).toList();

      final favorites = await _db
          .collection('users')
          .doc(uid)
          .collection('chatFavorites')
          .get();
      out['favoriteChats'] = favorites.docs.map((d) => d.id).toList();
    } catch (e) {
      AppLogger.w(_tag, 'exportData partial: $e');
    }
    return const JsonEncoder.withIndent('  ').convert(out);
  }

  /// Полное удаление аккаунта. Требует свежей аутентификации — поэтому
  /// принимаем пароль для повторного входа (reauthenticate).
  /// Удаляет: файлы в Storage, документ профиля, сам аккаунт Firebase Auth.
  Future<void> deleteAccount({required String password}) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Нет авторизованного пользователя');
    final email = user.email;
    if (email == null) throw StateError('У аккаунта нет email');

    // 1) Повторная аутентификация (обязательна для удаления).
    final cred = EmailAuthProvider.credential(email: email, password: password);
    await user.reauthenticateWithCredential(cred);

    final uid = user.uid;

    // 2) Файлы в Storage (best-effort).
    try {
      await _storage.deleteAllUserData(uid);
    } catch (e) {
      AppLogger.w(_tag, 'storage cleanup failed: $e');
    }

    // 3) Документ профиля и связанный реестр ника.
    try {
      final userDoc = await _db.collection('users').doc(uid).get();
      final usernameLower = userDoc.data()?['usernameLower'] as String?;
      if (usernameLower != null && usernameLower.isNotEmpty) {
        await _db.collection('usernames').doc(usernameLower).delete();
      }
      await _db.collection('users').doc(uid).delete();
    } catch (e) {
      AppLogger.w(_tag, 'firestore cleanup failed: $e');
    }

    // 4) Сам аккаунт.
    await user.delete();
  }

  Map<String, dynamic> _clean(Map<String, dynamic>? data) {
    if (data == null) return {};
    final m = <String, dynamic>{};
    data.forEach((k, v) {
      if (v is Timestamp) {
        m[k] = v.toDate().toIso8601String();
      } else if (v is GeoPoint) {
        m[k] = {'lat': v.latitude, 'lng': v.longitude};
      } else {
        m[k] = v;
      }
    });
    return m;
  }
}
