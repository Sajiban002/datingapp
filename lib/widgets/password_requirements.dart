import 'package:flutter/material.dart';

/// Правила «профессионального» пароля и проверка надёжности в реальном времени.
///
/// Используется на экранах регистрации/смены пароля: чек-лист с галочками
/// обновляется по мере ввода (как в Яндексе / Roblox).
class PasswordRules {
  static bool hasMinLength(String p) => p.length >= 8;
  static bool hasUpper(String p) => RegExp(r'[A-ZА-ЯЁ]').hasMatch(p);
  static bool hasLower(String p) => RegExp(r'[a-zа-яё]').hasMatch(p);
  static bool hasDigit(String p) => RegExp(r'\d').hasMatch(p);
  static bool hasSymbol(String p) =>
      RegExp(r'''[!@#$%^&*()_+\-=\[\]{};:'"\\|,.<>/?`~]''').hasMatch(p);

  /// Все правила в порядке отображения.
  static List<bool> checks(String p) =>
      [hasMinLength(p), hasUpper(p), hasLower(p), hasDigit(p), hasSymbol(p)];

  /// Пароль валиден, если выполнены все обязательные правила.
  static bool isValid(String p) => checks(p).every((e) => e);

  /// Оценка надёжности 0..1 для индикатора.
  static double score(String p) {
    if (p.isEmpty) return 0;
    final passed = checks(p).where((e) => e).length;
    var s = passed / 5.0;
    if (p.length >= 12) s = s + 0.15; // бонус за длину
    if (s > 1) s = 1;
    return s;
  }
}

/// Живой чек-лист требований к паролю + индикатор надёжности.
class PasswordRequirements extends StatelessWidget {
  const PasswordRequirements({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = password.isEmpty;
    final score = PasswordRules.score(password);

    const green = Color(0xFF30A46C);
    const amber = Color(0xFFF5A623);
    const red = Color(0xFFE5484D);

    String label;
    Color barColor;
    if (empty) {
      label = '';
      barColor = scheme.outline;
    } else if (score < 0.5) {
      label = 'Слабый пароль';
      barColor = red;
    } else if (score < 0.8) {
      label = 'Средний пароль';
      barColor = amber;
    } else {
      label = 'Надёжный пароль';
      barColor = green;
    }

    Widget rule(bool ok, String text) {
      final Color c;
      final IconData icon;
      if (ok) {
        c = green;
        icon = Icons.check_circle_rounded;
      } else if (empty) {
        c = scheme.onSurface.withOpacity(0.45);
        icon = Icons.radio_button_unchecked_rounded;
      } else {
        c = red;
        icon = Icons.cancel_rounded;
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.2,
                  color: ok
                      ? scheme.onSurface
                      : scheme.onSurface.withOpacity(empty ? 0.55 : 0.8),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withOpacity(0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outline.withOpacity(0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Индикатор надёжности
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: empty ? 0 : score,
                      minHeight: 6,
                      backgroundColor: scheme.outline.withOpacity(0.18),
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                ),
                if (!empty) ...[
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: barColor,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            rule(PasswordRules.hasMinLength(password), 'Минимум 8 символов'),
            rule(PasswordRules.hasUpper(password), 'Заглавная буква (A–Z)'),
            rule(PasswordRules.hasLower(password), 'Строчная буква (a–z)'),
            rule(PasswordRules.hasDigit(password), 'Цифра (0–9)'),
            rule(PasswordRules.hasSymbol(password), r'Спецсимвол (!@#$%…)'),
          ],
        ),
      ),
    );
  }
}
