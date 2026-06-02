import 'package:dating_app/utils/spam_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SpamGuard', () {
    test('пропускает сообщения в пределах лимита', () {
      final g = SpamGuard(maxPerWindow: 5);
      for (var i = 0; i < 5; i++) {
        expect(g.check('сообщение $i'), isNull);
      }
    });

    test('блокирует при превышении частоты', () {
      final g = SpamGuard(maxPerWindow: 3);
      g.check('a');
      g.check('b');
      g.check('c');
      expect(g.check('d'), isNotNull);
    });

    test('блокирует повтор одного и того же текста', () {
      final g = SpamGuard(maxPerWindow: 100, maxRepeats: 3);
      expect(g.check('спам'), isNull);
      expect(g.check('спам'), isNull);
      expect(g.check('спам'), isNotNull);
    });

    test('разный текст сбрасывает счётчик повторов', () {
      final g = SpamGuard(maxPerWindow: 100, maxRepeats: 3);
      g.check('спам');
      g.check('спам');
      g.check('другое');
      expect(g.check('спам'), isNull);
    });
  });
}
