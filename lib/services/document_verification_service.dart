import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'package:dating_app/config/vision_config.dart';
import 'package:dating_app/utils/app_logger.dart';

/// Результат авто-проверки документа.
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

/// Сервис верификации документов на базе Google Cloud Vision.
///
/// Раньше использовался on-device ML Kit; теперь распознавание текста (OCR)
/// и обнаружение лиц выполняются облачным Cloud Vision API — это точнее и
/// работает на всех платформах. Ключ задаётся в [VisionConfig].
class DocumentVerificationService {
  DocumentVerificationService._internal();

  static final DocumentVerificationService _instance =
      DocumentVerificationService._internal();
  factory DocumentVerificationService() => _instance;

  static const _tag = 'DocVerify';
  static const double _matchThreshold = 0.65;

  Future<void> dispose() async {}

  /// Включена ли авто-проверка в админ-панели.
  /// Если документа `settings/verification` нет — считаем включённой.
  Future<bool> isMlEnabled() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('settings')
          .doc('verification')
          .get();
      if (!doc.exists) return true;
      return doc.data()?['mlEnabled'] as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Распознаёт текст документа и сверяет имя с профилем.
  Future<DocumentCheckResult> checkDocument({
    required String imagePath,
    required String expectedName,
  }) async {
    if (!VisionConfig.isConfigured) {
      return _fail('Cloud Vision API не настроен (нет ключа).');
    }
    try {
      final annotations = await _annotate(
        imagePath,
        features: const [
          {'type': 'DOCUMENT_TEXT_DETECTION'},
        ],
      );
      if (annotations == null) {
        return _fail('Не удалось получить ответ от Cloud Vision.');
      }

      final raw = _extractText(annotations);
      final sim = _bestNameSimilarity(raw, expectedName);
      final matched = sim >= _matchThreshold;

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
      return _fail('Ошибка распознавания: $e');
    }
  }

  /// Считает количество лиц на изображении.
  Future<int> countFaces(String imagePath) async {
    if (!VisionConfig.isConfigured) return 0;
    try {
      final annotations = await _annotate(
        imagePath,
        features: const [
          {'type': 'FACE_DETECTION', 'maxResults': 10},
        ],
      );
      if (annotations == null) return 0;
      final faces = annotations['faceAnnotations'] as List?;
      return faces?.length ?? 0;
    } catch (e) {
      AppLogger.w(_tag, 'face detect failed: $e');
      return 0;
    }
  }

  // ── Cloud Vision ──────────────────────────────────────────────────────

  /// Отправляет изображение в Cloud Vision и возвращает первый ответ.
  Future<Map<String, dynamic>?> _annotate(
    String imagePath, {
    required List<Map<String, dynamic>> features,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final content = base64Encode(bytes);

    final body = jsonEncode({
      'requests': [
        {
          'image': {'content': content},
          'features': features,
        }
      ]
    });

    final resp = await http.post(
      VisionConfig.annotateUri(),
      headers: const {'Content-Type': 'application/json'},
      body: body,
    );

    if (resp.statusCode != 200) {
      AppLogger.w(_tag, 'vision http ${resp.statusCode}: ${resp.body}');
      return null;
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final responses = decoded['responses'] as List?;
    if (responses == null || responses.isEmpty) return null;

    final first = responses.first as Map<String, dynamic>;
    final error = first['error'] as Map<String, dynamic>?;
    if (error != null) {
      AppLogger.w(_tag, 'vision api error: ${error['message']}');
      return null;
    }
    return first;
  }

  String _extractText(Map<String, dynamic> annotations) {
    final full = annotations['fullTextAnnotation'] as Map<String, dynamic>?;
    if (full != null && full['text'] is String) {
      return full['text'] as String;
    }
    final list = annotations['textAnnotations'] as List?;
    if (list != null && list.isNotEmpty) {
      final first = list.first as Map<String, dynamic>;
      return (first['description'] as String?) ?? '';
    }
    return '';
  }

  DocumentCheckResult _fail(String reason) => DocumentCheckResult(
        recognizedText: '',
        matchedName: false,
        nameSimilarity: 0.0,
        faceCount: 0,
        passed: false,
        reason: reason,
      );

  // ── Сравнение имён ────────────────────────────────────────────────────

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
    for (var i = 0; i < tokens.length - 1; i++) {
      final pair = '${tokens[i]} ${tokens[i + 1]}';
      final s = _ratio(pair, cleanExpected);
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
    if (m == 0) return n;
    if (n == 0) return m;
    var prev = List<int>.generate(n + 1, (i) => i);
    var curr = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        curr[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }
}
