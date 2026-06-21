
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';

class VerificationService {
  VerificationService({
    FirebaseFirestore? firestore,
    StorageService? storageService,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _storage = storageService ?? StorageService();

  static const String _tag = 'VerificationService';
  static const String _usersCollection = 'users';
  static const String _requestsCollection = 'verification_requests';
  static const String _notificationsCollection = 'notifications';

  final FirebaseFirestore _db;
  final StorageService _storage;

  Future<void> submitRequest({
    required String userId,
    required dynamic selfie,
    required dynamic document,
    String documentType = 'passport',
  }) async {
    try {
      AppLogger.i(_tag, 'Отправка заявки верификации для $userId');

      final selfieUrl =
          await _storage.uploadVerificationDocument(userId, selfie, 'selfie');
      final documentUrl = await _storage.uploadVerificationDocument(
          userId, document, documentType);

      if (selfieUrl == null || documentUrl == null) {
        throw Exception('Не удалось загрузить документы');
      }

      final now = FieldValue.serverTimestamp();

      await _db.collection(_requestsCollection).doc(userId).set({
        'userId': userId,
        'selfieUrl': selfieUrl,
        'documentUrl': documentUrl,
        'documentType': documentType,
        'mode': 'manual',
        'status': 'pending',
        'submittedAt': now,
      });

      await _db.collection(_usersCollection).doc(userId).update({
        'verificationStatus': 'pending',
        'isVerified': false,
        'verificationSubmittedAt': now,
        'verificationReviewedAt': null,
        'verificationNotes': null,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'Ошибка при отправке заявки',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Подаёт авто-заявку и СРАЗУ выставляет вердикт ML.
  /// Возвращает true если ML одобрил, false если отклонил.
  /// Никакого ожидания 10 минут больше нет.
  Future<bool> submitAutoRequest({
    required String userId,
    required dynamic selfie,
    required dynamic document,
    required bool autoCheckPassed,
    required Map<String, dynamic> autoCheckData,
    String documentType = 'passport',
    String? verifiedName,
  }) async {
    try {
      final selfieUrl =
          await _storage.uploadVerificationDocument(userId, selfie, 'selfie');
      final documentUrl = await _storage.uploadVerificationDocument(
          userId, document, documentType);
      if (selfieUrl == null || documentUrl == null) {
        throw Exception('Не удалось загрузить документы');
      }

      final finalStatus = autoCheckPassed ? 'approved' : 'rejected';
      final now = FieldValue.serverTimestamp();
      final reason = autoCheckPassed
          ? null
          : 'Авто-проверка не пройдена. Документ или селфи не прошли распознавание.';
      // Имя берём из документа (паспорта), а не из ника аккаунта.
      final cleanName = verifiedName?.trim();
      final hasName = cleanName != null && cleanName.isNotEmpty;

      await _db.collection(_requestsCollection).doc(userId).set({
        'userId': userId,
        'selfieUrl': selfieUrl,
        'documentUrl': documentUrl,
        'documentType': documentType,
        'mode': 'auto',
        'status': finalStatus,
        'autoCheckPassed': autoCheckPassed,
        'autoCheck': autoCheckData,
        if (hasName) 'extractedName': cleanName,
        'submittedAt': now,
        'reviewedAt': now,
        'reviewedBy': 'vision',
        if (reason != null) 'reviewNotes': reason,
      });

      await _db.collection(_usersCollection).doc(userId).update({
        'verificationStatus': finalStatus,
        'isVerified': autoCheckPassed,
        'verificationSubmittedAt': now,
        'verificationReviewedAt': now,
        'verificationNotes': reason,
        // Подтверждённое имя из документа сохраняем при успешной проверке.
        if (autoCheckPassed && hasName) 'verifiedName': cleanName,
        if (autoCheckPassed && hasName) 'verifiedNameAt': now,
      });

      await _db.collection(_notificationsCollection).add({
        'userId': userId,
        'kind': autoCheckPassed
            ? 'verification_approved'
            : 'verification_rejected',
        'title': 'Spark',
        'body': autoCheckPassed
            ? 'Авто-верификация пройдена. Синяя галочка добавлена.'
            : 'Авто-проверка не прошла. Попробуйте загрузить чёткое фото документа и селфи.',
        'read': false,
        'createdAt': now,
      });

      return autoCheckPassed;
    } catch (e, st) {
      AppLogger.e(_tag, 'submitAutoRequest failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<bool> claimAutoApproval(String userId) async {
    try {
      final doc =
          await _db.collection(_requestsCollection).doc(userId).get();
      if (!doc.exists) return false;
      final data = doc.data()!;
      if (data['status'] != 'autoPending') return false;
      final passed = data['autoCheckPassed'] == true;
      final tsAt = data['autoApproveAt'];
      if (tsAt is! Timestamp) return false;
      final eta = tsAt.toDate();
      if (DateTime.now().isBefore(eta)) return false;

      if (!passed) {
        await _db.collection(_requestsCollection).doc(userId).update({
          'status': 'rejected',
          'reviewedAt': FieldValue.serverTimestamp(),
        });
        await _db.collection(_usersCollection).doc(userId).update({
          'verificationStatus': 'rejected',
          'isVerified': false,
          'verificationNotes':
              'Авто-проверка не пройдена. Используйте ручную верификацию.',
          'verificationReviewedAt': FieldValue.serverTimestamp(),
        });
        await _db.collection(_notificationsCollection).add({
          'userId': userId,
          'kind': 'verification_rejected',
          'title': 'Spark',
          'body':
              'Авто-проверка не прошла. Попробуйте ручную верификацию.',
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return false;
      }

      await _db.collection(_requestsCollection).doc(userId).update({
        'status': 'approved',
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      await _db.collection(_usersCollection).doc(userId).update({
        'verificationStatus': 'approved',
        'isVerified': true,
        'verificationReviewedAt': FieldValue.serverTimestamp(),
      });
      await _db.collection(_notificationsCollection).add({
        'userId': userId,
        'kind': 'verification_approved',
        'title': 'Spark',
        'body':
            'Авто-верификация пройдена. Синяя галочка добавлена в ваш профиль.',
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e, st) {
      AppLogger.e(_tag, 'claimAutoApproval failed',
          error: e, stackTrace: st);
      return false;
    }
  }

  Future<VerificationRequest?> getMyRequest(String userId) async {
    try {
      final doc =
          await _db.collection(_requestsCollection).doc(userId).get();
      if (!doc.exists) return null;
      return VerificationRequest.fromFirestore(doc);
    } catch (e, st) {
      AppLogger.e(_tag, 'Ошибка при получении заявки',
          error: e, stackTrace: st);
      return null;
    }
  }

  Stream<VerificationStatus> watchStatus(String userId) {
    return _db
        .collection(_usersCollection)
        .doc(userId)
        .snapshots()
        .map((doc) {
      final raw = doc.data()?['verificationStatus'] as String?;
      if (raw == null) return VerificationStatus.notSubmitted;
      return VerificationStatus.values.firstWhere(
        (e) => e.toString() == 'VerificationStatus.$raw',
        orElse: () => VerificationStatus.notSubmitted,
      );
    }).handleError((e, st) {
      AppLogger.w(_tag, 'watchStatus error: $e');
    }, test: (e) {
      final s = e.toString().toLowerCase();
      return s.contains('permission-denied') ||
          s.contains('insufficient permissions');
    });
  }

  Future<void> resetToNotSubmitted(String userId) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'verificationStatus': 'notSubmitted',
        'verificationNotes': null,
      });
      await _db.collection(_requestsCollection).doc(userId).delete();
    } catch (e, st) {
      AppLogger.e(_tag, 'Ошибка при сбросе статуса',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> approve(String userId) async {
    try {
      final reviewer = FirebaseAuth.instance.currentUser?.uid;
      final now = FieldValue.serverTimestamp();

      final batch = _db.batch();
      batch.update(
        _db.collection(_requestsCollection).doc(userId),
        {
          'status': 'approved',
          'reviewedAt': now,
          'reviewedBy': reviewer,
          'reviewNotes': null,
        },
      );
      batch.update(
        _db.collection(_usersCollection).doc(userId),
        {
          'isVerified': true,
          'verificationStatus': 'approved',
          'verificationReviewedAt': now,
          'verificationNotes': null,
        },
      );
      await batch.commit();
      await _pushNotification(
        userId: userId,
        title: 'Верификация одобрена',
        body: 'Твой профиль теперь с галочкой. Удачных знакомств!',
        kind: 'verification_approved',
      );
      AppLogger.i(_tag, 'Одобрена верификация пользователя $userId');
    } catch (e, st) {
      AppLogger.e(_tag, 'Ошибка при одобрении',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> reject(String userId, {required String reason}) async {
    try {
      final reviewer = FirebaseAuth.instance.currentUser?.uid;
      final now = FieldValue.serverTimestamp();
      final notes = reason.trim().isEmpty
          ? 'Документы не соответствуют требованиям'
          : reason.trim();

      final batch = _db.batch();
      batch.update(
        _db.collection(_requestsCollection).doc(userId),
        {
          'status': 'rejected',
          'reviewedAt': now,
          'reviewedBy': reviewer,
          'reviewNotes': notes,
        },
      );
      batch.update(
        _db.collection(_usersCollection).doc(userId),
        {
          'isVerified': false,
          'verificationStatus': 'rejected',
          'verificationReviewedAt': now,
          'verificationNotes': notes,
        },
      );
      await batch.commit();
      await _pushNotification(
        userId: userId,
        title: 'Верификация отменена',
        body: notes,
        kind: 'verification_rejected',
      );
      AppLogger.i(_tag, 'Отклонена верификация пользователя $userId');
    } catch (e, st) {
      AppLogger.e(_tag, 'Ошибка при отклонении',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> _pushNotification({
    required String userId,
    required String title,
    required String body,
    required String kind,
  }) async {
    try {
      await _db.collection(_notificationsCollection).add({
        'userId': userId,
        'title': title,
        'body': body,
        'kind': kind,
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      AppLogger.w(_tag, 'pushNotification failed: $e');
    }
  }
}
