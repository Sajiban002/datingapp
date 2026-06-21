import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'package:dating_app/config/vision_config.dart';
import 'package:dating_app/utils/app_logger.dart';

/// Результат биометрической проверки личности по документу.
///
/// Проверка больше НЕ опирается на ник/имя аккаунта. Источник истины —
/// сам паспорт: имя считывается с документа, лицо ищется и на селфи, и на
/// фото в документе, а их геометрия сравнивается между собой.
class IdentityCheckResult {
  IdentityCheckResult({
    required this.extractedName,
    required this.documentText,
    required this.selfieFaces,
    required this.documentFaces,
    required this.faceSimilarity,
    required this.passed,
    this.reason,
  });

  /// Имя, считанное из документа (паспорт/удостоверение). null — не нашли.
  final String? extractedName;

  /// Весь распознанный текст документа (для лога/модератора).
  final String documentText;

  /// Сколько лиц нашли на селфи (норма — ровно одно).
  final int selfieFaces;

  /// Сколько лиц нашли на документе (норма — есть фото лица).
  final int documentFaces;

  /// 0..1 — насколько геометрия лица на селфи близка к фото в документе.
  /// Это не настоящая биометрия, а нормированное сравнение пропорций лица,
  /// поэтому используется как мягкая подсказка, а не жёсткий барьер.
  final double faceSimilarity;

  /// Итоговый вердикт авто-проверки (мягкий режим).
  final bool passed;

  /// Причина отказа, если [passed] == false.
  final String? reason;

  bool get hasSelfieFace => selfieFaces == 1;
  bool get hasDocumentFace => documentFaces >= 1;
  bool get hasName => (extractedName ?? '').trim().isNotEmpty;
}

/// Сервис верификации документов на базе Google Cloud Vision.
///
/// Распознавание текста (OCR) и обнаружение лиц выполняются облачным
/// Cloud Vision API — это точнее on-device ML Kit и работает на всех
/// платформах. Ключ задаётся в [VisionConfig].
class DocumentVerificationService {
  DocumentVerificationService._internal();

  static final DocumentVerificationService _instance =
      DocumentVerificationService._internal();
  factory DocumentVerificationService() => _instance;

  static const _tag = 'DocVerify';

  /// Порог «похожести» лиц только для подсказки в UI (мягкий режим — не блокирует).
  static const double faceMatchHint = 0.62;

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

  /// Полная проверка личности: селфи + документ.
  ///
  /// Шаги:
  ///   1. OCR документа → считываем имя владельца (MRZ → подписи полей → запас).
  ///   2. Ищем лицо на документе (фото в паспорте) и на селфи.
  ///   3. Сравниваем геометрию лиц между собой (подсказка о совпадении).
  ///
  /// Имя аккаунта в проверке НЕ участвует.
  Future<IdentityCheckResult> verifyIdentity({
    required String selfiePath,
    required String documentPath,
  }) async {
    if (!VisionConfig.isConfigured) {
      return _fail('Cloud Vision API не настроен (нет ключа).');
    }
    try {
      // Документ: текст + лицо одним запросом. Селфи: только лицо.
      final docAnn = await _annotate(documentPath, features: const [
        {'type': 'DOCUMENT_TEXT_DETECTION'},
        {'type': 'FACE_DETECTION', 'maxResults': 5},
      ]);
      final selfieAnn = await _annotate(selfiePath, features: const [
        {'type': 'FACE_DETECTION', 'maxResults': 5},
      ]);
      if (docAnn == null || selfieAnn == null) {
        return _fail('Не удалось получить ответ от Cloud Vision.');
      }

      final text = _extractText(docAnn);
      final name = _extractName(text);
      final docFaces = (docAnn['faceAnnotations'] as List?) ?? const [];
      final selfieFaces = (selfieAnn['faceAnnotations'] as List?) ?? const [];

      final similarity = (docFaces.isNotEmpty && selfieFaces.isNotEmpty)
          ? _faceSimilarity(selfieFaces.first, docFaces.first)
          : 0.0;

      // Мягкий режим: достаточно одного лица на селфи, лица в документе и
      // считанного имени. Похожесть лиц — подсказка, не жёсткий барьер.
      final selfieOk = selfieFaces.length == 1;
      final docFaceOk = docFaces.isNotEmpty;
      final nameOk = (name ?? '').trim().isNotEmpty;
      final passed = selfieOk && docFaceOk && nameOk;

      String? reason;
      if (!selfieOk) {
        reason = selfieFaces.isEmpty
            ? 'На селфи не найдено лицо.'
            : 'На селфи несколько лиц — нужно одно.';
      } else if (!docFaceOk) {
        reason = 'На документе не найдено фото лица.';
      } else if (!nameOk) {
        reason = 'Не удалось считать имя с документа. Сфотографируйте чётче.';
      }

      return IdentityCheckResult(
        extractedName: name,
        documentText: text,
        selfieFaces: selfieFaces.length,
        documentFaces: docFaces.length,
        faceSimilarity: similarity,
        passed: passed,
        reason: reason,
      );
    } catch (e, st) {
      AppLogger.e(_tag, 'identity check failed', error: e, stackTrace: st);
      return _fail('Ошибка распознавания: $e');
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

  IdentityCheckResult _fail(String reason) => IdentityCheckResult(
        extractedName: null,
        documentText: '',
        selfieFaces: 0,
        documentFaces: 0,
        faceSimilarity: 0.0,
        passed: false,
        reason: reason,
      );

  // ── Извлечение имени из документа ─────────────────────────────────────

  /// Извлекает ФИО из распознанного текста паспорта/удостоверения.
  /// Стратегия: 1) машиночитаемая зона (MRZ), 2) подписи полей, 3) запасной
  /// эвристический разбор по «именным» строкам.
  String? _extractName(String raw) {
    if (raw.trim().isEmpty) return null;
    final lines = raw
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    return _nameFromMrz(lines) ??
        _nameFromLabels(lines) ??
        _nameFallback(lines);
  }

  /// MRZ: строка вида `P<KAZSURNAME<<GIVEN<NAMES<<<<<<<<<<`.
  String? _nameFromMrz(List<String> lines) {
    for (final l in lines) {
      final u = l.toUpperCase().replaceAll(' ', '');
      if (!u.contains('<<')) continue;
      // Отрезаем префикс типа документа и кода страны: P<KAZ, IDKAZ, …
      var body = u;
      final m = RegExp(r'^[A-Z0-9]{1,2}<?[A-Z]{3}').firstMatch(body);
      if (m != null) body = body.substring(m.end);
      final parts = body.split('<<');
      if (parts.isEmpty) continue;
      final surname = parts[0].replaceAll('<', ' ').trim();
      final given =
          parts.length > 1 ? parts[1].replaceAll('<', ' ').trim() : '';
      final full =
          '$given $surname'.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (full.length >= 4 && RegExp(r'^[A-Z ]+$').hasMatch(full)) {
        return _titleCase(full);
      }
    }
    return null;
  }

  static const _nameLabels = [
    'surname',
    'given names',
    'given name',
    'name',
    'тег', // тегі / тек
    'аты',
    'есім',
    'фамилия',
    'имя',
    'отчество',
  ];

  String? _nameFromLabels(List<String> lines) {
    final out = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final low = lines[i].toLowerCase();
      final isLabel = _nameLabels.any((k) => low.contains(k));
      if (!isLabel) continue;
      // Значение — после двоеточия на той же строке или на следующей.
      String? value;
      final colon = lines[i].indexOf(':');
      if (colon >= 0 && colon < lines[i].length - 1) {
        value = lines[i].substring(colon + 1).trim();
      }
      if ((value == null || value.isEmpty) && i + 1 < lines.length) {
        value = lines[i + 1].trim();
      }
      if (value != null && _looksLikeName(value)) out.add(value);
      if (out.length >= 2) break; // фамилия + имя достаточно
    }
    if (out.isEmpty) return null;
    return _titleCase(out.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim());
  }

  String? _nameFallback(List<String> lines) {
    String? best;
    var bestScore = 0;
    for (final l in lines) {
      if (!_looksLikeName(l)) continue;
      final words = l.split(RegExp(r'\s+'));
      if (words.length < 2 || words.length > 4) continue;
      // Предпочитаем строки с большим числом заглавных букв (как в паспорте).
      final score = l.replaceAll(RegExp(r'[^A-ZА-ЯЁ]'), '').length;
      if (score > bestScore) {
        bestScore = score;
        best = l;
      }
    }
    return best == null ? null : _titleCase(best.trim());
  }

  bool _looksLikeName(String s) {
    final t = s.trim();
    if (t.length < 4 || t.length > 40) return false;
    if (RegExp(r'[0-9]').hasMatch(t)) return false;
    final letters = RegExp(r'[A-Za-zА-Яа-яЁёҚқҒғҰұҮүӘәІіҢңӨөҺһ]')
        .allMatches(t)
        .length;
    return letters >= t.length * 0.7;
  }

  String _titleCase(String s) => s
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  // ── Сравнение лиц (мягкая геометрическая подсказка) ───────────────────

  /// Грубая оценка «похожести» двух лиц по геометрии ключевых точек Vision.
  /// Это НЕ настоящая биометрия (Cloud Vision её не предоставляет), а
  /// нормированное сравнение пропорций лица. Используется как мягкая
  /// подсказка о совпадении селфи и фото в документе.
  double _faceSimilarity(dynamic faceA, dynamic faceB) {
    final a = _normalizedLandmarks(faceA);
    final b = _normalizedLandmarks(faceB);
    if (a == null || b == null) return 0.0;
    final keys = a.keys.where(b.containsKey).toList();
    if (keys.length < 5) return 0.0;
    var sum = 0.0;
    for (final k in keys) {
      final pa = a[k]!;
      final pb = b[k]!;
      final dx = pa[0] - pb[0];
      final dy = pa[1] - pb[1];
      sum += math.sqrt(dx * dx + dy * dy);
    }
    final meanDist = sum / keys.length;
    // meanDist ~0 → идентичные пропорции; ~0.5+ → заметно разные.
    return (1.0 - meanDist / 0.5).clamp(0.0, 1.0);
  }

  /// Точки лица в системе координат, выровненной по глазам: центр между
  /// глазами = (0,0), расстояние между глазами = 1, линия глаз горизонтальна.
  /// Так сравнение не зависит от масштаба, сдвига и поворота головы.
  Map<String, List<double>>? _normalizedLandmarks(dynamic face) {
    if (face is! Map) return null;
    final list = face['landmarks'] as List?;
    if (list == null || list.isEmpty) return null;
    final raw = <String, List<double>>{};
    for (final lm in list) {
      if (lm is! Map) continue;
      final type = lm['type'] as String?;
      final pos = lm['position'] as Map?;
      if (type == null || pos == null) continue;
      final x = (pos['x'] as num?)?.toDouble();
      final y = (pos['y'] as num?)?.toDouble();
      if (x == null || y == null) continue;
      raw[type] = [x, y];
    }
    final le = raw['LEFT_EYE'];
    final re = raw['RIGHT_EYE'];
    if (le == null || re == null) return null;
    final cx = (le[0] + re[0]) / 2;
    final cy = (le[1] + re[1]) / 2;
    final ex = re[0] - le[0];
    final ey = re[1] - le[1];
    final eyeDist = math.sqrt(ex * ex + ey * ey);
    if (eyeDist < 1e-3) return null;
    final ang = math.atan2(ey, ex);
    final cosA = math.cos(-ang);
    final sinA = math.sin(-ang);
    final out = <String, List<double>>{};
    raw.forEach((k, p) {
      final tx = (p[0] - cx) / eyeDist;
      final ty = (p[1] - cy) / eyeDist;
      out[k] = [
        tx * cosA - ty * sinA,
        tx * sinA + ty * cosA,
      ];
    });
    return out;
  }
}
