import 'dart:typed_data';

import 'package:dating_app/utils/gif_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GifUtils.durationSeconds', () {
    test('не-GIF возвращает 0', () {
      final notGif = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      expect(GifUtils.durationSeconds(notGif), 0);
    });

    test('суммирует задержки кадров (2 кадра по 0.5 c = 1.0 c)', () {
      final bytes = <int>[
        0x47, 0x49, 0x46, 0x38, 0x39, 0x61,
        0x21, 0xF9, 0x04, 0x00, 50, 0x00, 0x00, 0x00,
        0x21, 0xF9, 0x04, 0x00, 50, 0x00, 0x00, 0x00,
      ];
      final d = GifUtils.durationSeconds(Uint8List.fromList(bytes));
      expect(d, closeTo(1.0, 0.001));
    });

    test('нулевая задержка кадра считается как 0.1 c', () {
      final bytes = <int>[
        0x47, 0x49, 0x46, 0x38, 0x39, 0x61,
        0x21, 0xF9, 0x04, 0x00, 0, 0x00, 0x00, 0x00,
      ];
      final d = GifUtils.durationSeconds(Uint8List.fromList(bytes));
      expect(d, closeTo(0.1, 0.001));
    });
  });
}
