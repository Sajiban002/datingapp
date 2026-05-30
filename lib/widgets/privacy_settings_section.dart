

import 'package:dating_app/services/privacy_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class PrivacySettingsSection extends StatefulWidget {
  const PrivacySettingsSection({super.key});

  @override
  State<PrivacySettingsSection> createState() => _PrivacySettingsSectionState();
}

class _PrivacySettingsSectionState extends State<PrivacySettingsSection>
    with SingleTickerProviderStateMixin {
  final PrivacyService _service = PrivacyService();
  bool _expanded = false;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;

    return StreamBuilder<PrivacySettings>(
      stream: _service.watch(uid),
      initialData: const PrivacySettings(),
      builder: (context, snap) {
        final settings = snap.data ?? const PrivacySettings();
        final activeRestrictions = _countActive(settings);

        return Material(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              children: [
                InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: scheme.primary.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.tune_rounded,
                            color: scheme.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Настройки приватности',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                activeRestrictions == 0
                                    ? 'Принимаю всё, виден всем'
                                    : '$activeRestrictions ${_plural(activeRestrictions, ['ограничение', 'ограничения', 'ограничений'])} включено',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: activeRestrictions == 0
                                      ? scheme.onSurface.withOpacity(0.6)
                                      : scheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: scheme.onSurface.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: !_expanded
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          children: [
                            Divider(
                              height: 1,
                              color: Theme.of(context).dividerColor,
                            ),
                            _ToggleRow(
                              icon: Icons.visibility_off_rounded,
                              title: 'Не показывать в карточках',
                              subtitle:
                                  'Меня не увидят в Ленте и при поиске',
                              value: settings.hideFromCards,
                              onChanged: (v) => _save(uid,
                                  settings.copyWith(hideFromCards: v)),
                            ),
                            _divider(context),
                            _ToggleRow(
                              icon: Icons.circle,
                              title: 'Показывать статус «в сети»',
                              subtitle:
                                  'Если выключить — я всегда выгляжу офлайн',
                              value: settings.showOnline,
                              onChanged: (v) => _save(
                                  uid, settings.copyWith(showOnline: v)),
                            ),
                            _divider(context),
                            _ToggleRow(
                              icon: Icons.keyboard_rounded,
                              title: 'Показывать «печатает…»',
                              subtitle:
                                  'Собеседник видит, когда вы набираете текст',
                              value: settings.showActivity,
                              onChanged: (v) => _save(
                                  uid, settings.copyWith(showActivity: v)),
                            ),
                            _divider(context),
                            _ToggleRow(
                              icon: Icons.call_rounded,
                              title: 'Принимать звонки',
                              subtitle: 'Если выключить — мне нельзя звонить',
                              value: settings.allowCalls,
                              onChanged: (v) =>
                                  _save(uid, settings.copyWith(allowCalls: v)),
                            ),
                            _divider(context),
                            _ToggleRow(
                              icon: Icons.image_rounded,
                              title: 'Принимать фото',
                              subtitle: 'Фото в личных сообщениях',
                              value: settings.allowPhotos,
                              onChanged: (v) => _save(uid,
                                  settings.copyWith(allowPhotos: v)),
                            ),
                            _divider(context),
                            _ToggleRow(
                              icon: Icons.mic_rounded,
                              title: 'Принимать голосовые',
                              subtitle: 'Аудио-сообщения от других',
                              value: settings.allowVoice,
                              onChanged: (v) =>
                                  _save(uid, settings.copyWith(allowVoice: v)),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _divider(BuildContext context) => Divider(
        height: 1,
        indent: 56,
        color: Theme.of(context).dividerColor,
      );

  Future<void> _save(String uid, PrivacySettings s) async {
    try {
      await _service.update(uid, s);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось сохранить: $e'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  int _countActive(PrivacySettings s) {
    int n = 0;
    if (s.hideFromCards) n++;
    if (!s.allowCalls) n++;
    if (!s.allowPhotos) n++;
    if (!s.allowVoice) n++;
    return n;
  }

  String _plural(int n, List<String> forms) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return forms[0];
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return forms[1];
    }
    return forms[2];
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Icon(icon, color: scheme.onSurface.withOpacity(0.7), size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeColor: scheme.primary,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
