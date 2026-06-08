import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Глобальный режим «Не беспокоить».
///
/// Когда включён — приложение не показывает всплывающие баннеры (новые
/// сообщения, лайки, друзья в сети и т.п.). Входящие звонки им не управляются:
/// они идут отдельным экраном, чтобы их нельзя было пропустить.
///
/// Состояние хранится локально (shared_preferences) и переживает перезапуск.
class DndService {
  DndService._();
  static final DndService instance = DndService._();

  static const String _key = 'dnd_enabled';

  /// Текущее состояние «Не беспокоить». Слушайте, чтобы обновлять UI.
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  bool get isOn => enabled.value;

  /// Загружает сохранённое состояние. Вызывается один раз на старте приложения.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_key) ?? false;
    } catch (_) {
      // Не критично — остаёмся в значении по умолчанию (выключено).
    }
  }

  Future<void> set(bool value) async {
    if (enabled.value == value) return;
    enabled.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }

  Future<void> toggle() => set(!enabled.value);
}
