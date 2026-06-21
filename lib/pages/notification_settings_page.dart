import 'package:dating_app/services/dnd_service.dart';
import 'package:dating_app/services/notification_settings_service.dart';
import 'package:flutter/material.dart';

/// Экран «Уведомления»: общий переключатель «Не беспокоить» + тонкая
/// настройка по разделам (личные сообщения, группы, лайки, друзья, карта).
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dnd = DndService.instance;
    final settings = NotificationSettingsService.instance;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Уведомления',
            style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // Общий выключатель «Не беспокоить».
          ValueListenableBuilder<bool>(
            valueListenable: dnd.enabled,
            builder: (context, dndOn, _) {
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: dndOn
                      ? scheme.primary.withOpacity(0.08)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.do_not_disturb_on_rounded,
                          color: scheme.primary, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Не беспокоить',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface)),
                          const SizedBox(height: 2),
                          Text('Отключает все всплывающие уведомления',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurface.withOpacity(0.6))),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: dndOn,
                      activeColor: scheme.primary,
                      onChanged: (v) => dnd.set(v),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Разделы',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface.withOpacity(0.5))),
          ),
          // Переключатели по разделам. Заблокированы, когда включён DND.
          ValueListenableBuilder<bool>(
            valueListenable: dnd.enabled,
            builder: (context, dndOn, _) {
              return ValueListenableBuilder<Map<NotifCategory, bool>>(
                valueListenable: settings.settings,
                builder: (context, map, __) {
                  return Opacity(
                    opacity: dndOn ? 0.4 : 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: Theme.of(context).dividerColor),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0;
                              i < NotifCategory.values.length;
                              i++) ...[
                            if (i > 0)
                              Divider(
                                  height: 1,
                                  indent: 64,
                                  color: Theme.of(context).dividerColor),
                            _CategoryTile(
                              category: NotifCategory.values[i],
                              value: map[NotifCategory.values[i]] ?? true,
                              enabled: !dndOn,
                              onChanged: (v) =>
                                  settings.set(NotifCategory.values[i], v),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Уведомления приходят не чаще одного в 5 секунд — остальные '
            'события за это время копятся в счётчике, чтобы не было спама.',
            style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: scheme.onSurface.withOpacity(0.5)),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final NotifCategory category;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(category.icon, color: scheme.primary, size: 19),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(category.title,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface)),
                const SizedBox(height: 2),
                Text(category.subtitle,
                    style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: scheme.onSurface.withOpacity(0.6))),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeColor: scheme.primary,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}
