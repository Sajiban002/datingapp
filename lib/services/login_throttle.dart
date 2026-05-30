/// Умная защита от перебора пароля (anti-bruteforce) с эскалацией блокировки.
///
/// Логика:
///   • 3 неверные попытки  → подсказка «Забыли пароль? Можно создать новый».
///   • 5 неверных попыток  → блокировка. Длительность растёт по ступеням:
///         1 мин → 5 мин → 15 мин → 1 час → 24 часа (максимум).
///   • Каждая следующая блокировка — на ступень выше.
///   • Успешный вход сбрасывает счётчик И ступень: следующая блокировка
///     снова начнётся с 1 минуты.
///
/// Состояние держится в памяти процесса (по email). Для диплома этого
/// достаточно; в продакшене стоило бы хранить серверно.
class LoginThrottle {
  LoginThrottle._();
  static final LoginThrottle instance = LoginThrottle._();

  static const int hintAfter = 3;
  static const int lockAfter = 5;

  /// Ступени длительности блокировки.
  static const List<Duration> _ladder = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
    Duration(hours: 24),
  ];

  final Map<String, _Attempt> _byEmail = {};

  String _key(String email) => email.trim().toLowerCase();

  /// Сколько осталось до конца блокировки (или null, если не заблокирован).
  Duration? lockRemaining(String email) {
    final a = _byEmail[_key(email)];
    if (a?.lockUntil == null) return null;
    final left = a!.lockUntil!.difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  bool isLocked(String email) => lockRemaining(email) != null;

  /// Показывать ли подсказку про сброс пароля.
  bool shouldShowForgotHint(String email) =>
      (_byEmail[_key(email)]?.failures ?? 0) >= hintAfter;

  /// Зафиксировать неверную попытку. Возвращает результат для UI.
  ThrottleResult registerFailure(String email) {
    final k = _key(email);
    final a = _byEmail.putIfAbsent(k, () => _Attempt());
    a.failures++;

    if (a.failures >= lockAfter) {
      final dur = _ladder[a.stage.clamp(0, _ladder.length - 1)];
      a.lockUntil = DateTime.now().add(dur);
      a.stage = (a.stage + 1).clamp(0, _ladder.length - 1);
      a.failures = 0; // даём попытки снова после разблокировки
      return ThrottleResult(locked: true, lockDuration: dur);
    }
    return ThrottleResult(
      locked: false,
      showForgotHint: a.failures >= hintAfter,
    );
  }

  /// Успешный вход — полный сброс счётчика и ступени.
  void registerSuccess(String email) => _byEmail.remove(_key(email));

  /// Человекочитаемая длительность: «1 минуту», «5 минут», «1 час», «24 часа».
  static String humanize(Duration d) {
    if (d.inHours >= 24) return '24 часа';
    if (d.inHours >= 1) return '${d.inHours} ч';
    final m = d.inMinutes < 1 ? 1 : d.inMinutes;
    return '$m мин';
  }
}

class _Attempt {
  int failures = 0;
  int stage = 0;
  DateTime? lockUntil;
}

class ThrottleResult {
  ThrottleResult({
    required this.locked,
    this.lockDuration,
    this.showForgotHint = false,
  });

  final bool locked;
  final Duration? lockDuration;
  final bool showForgotHint;
}
