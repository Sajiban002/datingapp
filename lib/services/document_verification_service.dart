import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'package:dating_app/utils/app_logger.dart';

class DocumentCheckResult {
  DocumentCheckResult({
    required this.recognizedText,
    required this.matchedName,
    required this.nameSimilarity,
    required this.faceCount,
    required this.passed,
    this.reason,
  });

  final String recognizedText;
  final bool matchedName;
  final double nameSimilarity;
  final int faceCount;
  final bool passed;
  final String? reason;
}

class DocumentVerificationService {
  static const _tag = 'DocVerify';

  Future<DocumentCheckResult> checkDocument({
    required String imagePath,
    required String expectedName,
  }) async {
    if (kIsWeb) {
      return DocumentCheckResult(
        recognizedText: '',
        matchedName: false,
        nameSimilarity: 0.0,
        faceCount: 0,
        passed: false,
        reason: 'Авто-проверка работает только на мобильном устройстве.',
      );
    }
    try {
      final input = InputImage.fromFilePath(imagePath);
      final rec = TextRecognizer(script: TextRecognitionScript.latin);
      final result = await rec.processImage(input);
      await rec.close();

      final raw = result.text;
      final sim = _bestNameSimilarity(raw, expectedName);
      final matched = sim >= 0.65;

      return DocumentCheckResult(
        recognizedText: raw,
        matchedName: matched,
        nameSimilarity: sim,
        faceCount: 0,
        passed: matched,
        reason: matched ? null : 'Имя на документе не совпало с профилем.',
      );
    } catch (e, st) {
      AppLogger.e(_tag, 'doc check failed', error: e, stackTrace: st);
      return DocumentCheckResult(
        recognizedText: '',
        matchedName: false,
        nameSimilarity: 0.0,
        faceCount: 0,
        passed: false,
        reason: 'Ошибка распознавания: $e',
      );
    }
  }

  Future<int> countFaces(String imagePath) async {
    if (kIsWeb) return 1;
    try {
      final input = InputImage.fromFilePath(imagePath);
      final detector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          enableLandmarks: false,
        ),
      );
      final faces = await detector.processImage(input);
      await detector.close();
      return faces.length;
    } catch (e) {
      AppLogger.w(_tag, 'face detect failed: $e');
      return 0;
    }
  }

  double _bestNameSimilarity(String recognized, String expected) {
    final cleanExpected = _normalize(expected);
    if (cleanExpected.isEmpty) return 0.0;
    final tokens = _tokenize(recognized);
    if (tokens.isEmpty) return 0.0;

    double best = 0.0;
    for (final w in tokens) {
      final s = _ratio(w, cleanExpected);
      if (s > best) best = s;
    }
    final twoGrams = <String>[];
    for (var i = 0; i < tokens.length - 1; i++) {
      twoGrams.add('${tokens[i]} ${tokens[i + 1]}');
    }
    for (final p in twoGrams) {
      final s = _ratio(p, cleanExpected);
      if (s > best) best = s;
    }
    return best;
  }

  String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-zа-я0-9 ]'), '').trim();

  List<String> _tokenize(String s) => _normalize(s)
      .split(RegExp(r'\s+'))
      .where((w) => w.length >= 3)
      .toList();

  double _ratio(String a, String b) {
    if (a == b) return 1.0;
    final la = a.length;
    final lb = b.length;
    if (la == 0 || lb == 0) return 0.0;
    final dist = _levenshtein(a, b);
    final maxLen = la > lb ? la : lb;
    return 1.0 - dist / maxLen;
  }

  int _levenshtein(String a, String b) {
    final m = a.length;
    final n = b.length;
    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
    for (var i = 0; i <= m; i++) dp[i][0] = i;
    for (var j = 0; j <= n; j++) dp[0][j] = j;
    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final del = dp[i - 1][j] + 1;
        final ins = dp[i][j - 1] + 1;
        final sub = dp[i - 1][j - 1] + cost;
        dp[i][j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
    }
    return dp[m][n];
  }
}
