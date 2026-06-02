import 'dart:convert';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/config/api_config.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Отслеживание устройств входа. При входе с нового устройства создаёт
/// in-app уведомление и просит бэкенд отправить письмо «новый вход».
class DeviceService {
  DeviceService._();
  static final DeviceService instance = DeviceService._();

  static const String _tag = 'DeviceService';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Ключ устройства. Без сторонних плагинов используем платформу как грубый
  /// идентификатор (новая ОС = новое устройство).
  String get _deviceKey {
    if (kIsWeb) return 'web';
    try {
      return Platform.operatingSystem; // android / ios / windows / macos / linux
    } catch (_) {
      return 'unknown';
    }
  }

  String get _deviceLabel {
    switch (_deviceKey) {
      case 'android':
        return 'Android-устройство';
      case 'ios':
        return 'iPhone / iPad';
      case 'windows':
        return 'компьютер Windows';
      case 'macos':
        return 'Mac';
      case 'web':
        return 'браузер (веб)';
      default:
        return _deviceKey;
    }
  }

  /// Вызывать после успешного входа.
  Future<void> checkAndRecord() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final ref = _db
        .collection('users')
        .doc(user.uid)
        .collection('devices')
        .doc(_deviceKey);
    try {
      final snap = await ref.get();
      if (snap.exists) {
        await ref.set({'lastLoginAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true));
        return; // знакомое устройство — молчим
      }

      // Новое устройство.
      await ref.set({
        'platform': _deviceKey,
        'firstLoginAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
      });

      await _db.collection('notifications').add({
        'userId': user.uid,
        'kind': 'new_device_login',
        'title': 'Spark',
        'body': 'Новый вход в ваш аккаунт с устройства: $_deviceLabel. '
            'Если это были не вы — смените пароль.',
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Письмо через бэкенд (best-effort). Шлём только если задан реальный
      // адрес бэкенда — иначе не дёргаем несуществующий localhost.
      final email = user.email;
      if (email != null && ApiConfig.isConfigured) {
        try {
          await http.post(
            ApiConfig.newDeviceUri(),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'device': _deviceLabel,
              'when': DateTime.now().toIso8601String(),
            }),
          );
        } catch (e) {
          AppLogger.w(_tag, 'new-device email request failed: $e');
        }
      }
    } catch (e) {
      AppLogger.w(_tag, 'checkAndRecord failed: $e');
    }
  }
}
