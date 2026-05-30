/// Простая защита от спама/флуда в чатах и комнатах.
///
/// Ограничивает частоту сообщений (не больше [maxPerWindow] за [window]) и
/// блокирует повтор одного и того же текста подряд ([maxRepeats] раз).
/// Состояние держится в памяти на время жизни экрана.
class SpamGuard {
  SpamGuard({
    this.maxPerWindow = 5,
    this.window = const Duration(seconds: 10),
    this.maxRepeats = 3,
  });

  final int maxPerWindow;
  final Duration window;
  final int maxRepeats;

  final List<DateTime> _times = [];
  String? _lastText;
  int _repeat = 0;

  /// Возвращает null, если можно отправлять, либо текст ошибки для пользователя.
  String? check(String text) {
    final now = DateTime.now();
    _times.removeWhere((t) => now.difference(t) > window);

    if (_times.length >= maxPerWindow) {
      return 'Слишком много сообщений подряд. Подождите пару секунд.';
    }

    if (text == _lastText) {
      _repeat++;
    } else {
      _repeat = 0;
      _lastText = text;
    }
    if (_repeat >= maxRepeats) {
      return 'Не отправляйте одно и то же сообщение несколько раз.';
    }

    _times.add(now);
    return null;
  }
}
