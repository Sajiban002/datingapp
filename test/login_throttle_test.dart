import 'package:dating_app/services/login_throttle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LoginThrottle', () {
    test('после 3 неудач показывает подсказку про сброс пароля', () {
      final t = LoginThrottle.instance;
      const email = 'hint@test.com';
      t.registerSuccess(email);
      t.registerFailure(email);
      t.registerFailure(email);
      final r = t.registerFailure(email);
      expect(r.showForgotHint, isTrue);
      expect(r.locked, isFalse);
    });

    test('на 5-й неудаче блокирует на 1 минуту', () {
      final t = LoginThrottle.instance;
      const email = 'lock@test.com';
      t.registerSuccess(email);
      for (var i = 0; i < 4; i++) {
        t.registerFailure(email);
      }
      final r = t.registerFailure(email);
      expect(r.locked, isTrue);
      expect(r.lockDuration, const Duration(minutes: 1));
      expect(t.isLocked(email), isTrue);
    });

    test('блокировки растут: 1 → 5 → 15 минут', () {
      final t = LoginThrottle.instance;
      const email = 'ladder@test.com';
      t.registerSuccess(email);

      Duration lockOnce() {
        Duration? d;
        for (var i = 0; i < 5; i++) {
          final r = t.registerFailure(email);
          if (r.locked) d = r.lockDuration;
        }
        return d!;
      }

      expect(lockOnce(), const Duration(minutes: 1));
      expect(lockOnce(), const Duration(minutes: 5));
      expect(lockOnce(), const Duration(minutes: 15));
    });

    test('успешный вход сбрасывает ступень обратно на 1 минуту', () {
      final t = LoginThrottle.instance;
      const email = 'reset@test.com';
      t.registerSuccess(email);
      for (var i = 0; i < 10; i++) {
        t.registerFailure(email);
      }
      t.registerSuccess(email);
      Duration? d;
      for (var i = 0; i < 5; i++) {
        final r = t.registerFailure(email);
        if (r.locked) d = r.lockDuration;
      }
      expect(d, const Duration(minutes: 1));
    });
  });
}
