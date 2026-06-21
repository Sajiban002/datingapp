import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Категории всплывающих уведомлений (верхние баннеры). Пользователь может
/// включать/выключать каждую отдельно на экране «Настройки уведомлений».
enum NotifCategory {
  personalMessages,
  groupMessages,
  likes,
  friends,
  map,
}

extension NotifCategoryX on NotifCategory {
  String get title {
    switch (this) {
      case NotifCategory.personalMessages:
        return 'Личные сообщения';
      case NotifCategory.groupMessages:
        return 'Сообщения в группах';
      case NotifCategory.likes:
        return 'Лайки и взаимные';
      case NotifCategory.friends:
        return 'Заявки в друзья';
      case NotifCategory.map:
        return 'Карта';
    }
  }

  String get subtitle {
    switch (this) {
      case NotifCategory.personalMessages:
        return 'Новые сообщения в личных чатах';
      case NotifCategory.groupMessages:
        return 'Новые сообщения в комнатах';
      case NotifCategory.likes:
        return 'Когда вас лайкнули или поставили взаимный лайк';
      case NotifCategory.friends:
        return 'Когда приняли вашу заявку в друзья';
      case NotifCategory.map:
        return 'Активность друзей рядом на карте';
    }
  }

  IconData get icon {
    switch (this) {
      case NotifCategory.personalMessages:
        return Icons.chat_bubble_rounded;
      case NotifCategory.groupMessages:
        return Icons.groups_rounded;
      case NotifCategory.likes:
        return Icons.favorite_rounded;
      case NotifCategory.friends:
        return Icons.person_add_alt_1_rounded;
      case NotifCategory.map:
        return Icons.map_rounded;
    }
  }

  String get _prefsKey => 'notif_\$name';
}

/// Настройки уведомлений по разделам. Хранятся локально (shared_preferences)
/// и переживают перезапуск — как и [DndService]. Баннер ([InAppBanner])
/// перед показом проверяет, включена ли категория.
class NotificationSettingsService {
  NotificationSettingsService._();
  static final NotificationSettingsService instance =
      NotificationSettingsService._();

  /// Текущее состояние всех категорий. Слушайте, чтобы обновлять UI настроек.
  final ValueNotifier<Map<NotifCategory, bool>> settings =
      ValueNotifier<Map<NotifCategory, bool>>({
    for (final c in NotifCategory.values) c: true,
  });

  bool isEnabled(NotifCategory category) => settings.value[category] ?? true;

  /// Загружает сохранённое состояние. Вызывается один раз на старте приложения.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = <NotifCategory, bool>{};
      for (final c in NotifCategory.values) {
        map[c] = prefs.getBool(c._prefsKey) ?? true;
      }
      settings.value = map;
    } catch (_) {
      // Не критично — остаёмся со значениями по умолчанию (всё включено).
    }
  }

  Future<void> set(NotifCategory category, bool value) async {
    final map = Map<NotifCategory, bool>.from(settings.value);
    if (map[category] == value) return;
    map[category] = value;
    settings.value = map;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(category._prefsKey, value);
    } catch (_) {}
  }

  Future<void> toggle(NotifCategory category) =>
      set(category, !isEnabled(category));
}
