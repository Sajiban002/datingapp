
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/utils/app_logger.dart';

enum ReportReason {
  spam,
  fake,
  inappropriate,
  harassment,
  underage,
  other,
}

extension ReportReasonX on ReportReason {
  String get raw {
    switch (this) {
      case ReportReason.spam:
        return 'spam';
      case ReportReason.fake:
        return 'fake';
      case ReportReason.inappropriate:
        return 'inappropriate';
      case ReportReason.harassment:
        return 'harassment';
      case ReportReason.underage:
        return 'underage';
      case ReportReason.other:
        return 'other';
    }
  }

  String get displayName {
    switch (this) {
      case ReportReason.spam:
        return 'Спам или реклама';
      case ReportReason.fake:
        return 'Фейковый профиль';
      case ReportReason.inappropriate:
        return 'Неподобающий контент';
      case ReportReason.harassment:
        return 'Оскорбления, домогательства';
      case ReportReason.underage:
        return 'Несовершеннолетний';
      case ReportReason.other:
        return 'Другое';
    }
  }
}

class ModerationService {
  static const String _tag = 'ModerationService';
  static const String _users = 'users';
  static const String _blocks = 'blocks';
  static const String _blockedBy = 'blockedBy';
  static const String _reports = 'reports';
  static const String _friendsSub = 'friends';
  static const String _requests = 'friend_requests';

  final FirebaseFirestore _db;
  ModerationService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  Future<void> blockUser({
    required String myUid,
    required String otherUid,
  }) async {
    if (myUid == otherUid) {
      throw ArgumentError('Нельзя заблокировать самого себя');
    }
    try {
      final now = FieldValue.serverTimestamp();
      final batch = _db.batch();

      batch.set(
        _db.collection(_users).doc(myUid).collection(_blocks).doc(otherUid),
        {'uid': otherUid, 'since': now},
      );
      batch.set(
        _db
            .collection(_users)
            .doc(otherUid)
            .collection(_blockedBy)
            .doc(myUid),
        {'uid': myUid, 'since': now},
      );

      batch.delete(_db
          .collection(_users)
          .doc(myUid)
          .collection(_friendsSub)
          .doc(otherUid));
      batch.delete(_db
          .collection(_users)
          .doc(otherUid)
          .collection(_friendsSub)
          .doc(myUid));

      final reqA = '${myUid}_$otherUid';
      final reqB = '${otherUid}_$myUid';
      batch.set(
        _db.collection(_requests).doc(reqA),
        {'status': 'cancelled', 'respondedAt': now},
        SetOptions(merge: true),
      );
      batch.set(
        _db.collection(_requests).doc(reqB),
        {'status': 'cancelled', 'respondedAt': now},
        SetOptions(merge: true),
      );

      await batch.commit();
      AppLogger.i(_tag, 'block($myUid → $otherUid) ok');
    } catch (e, st) {
      AppLogger.e(_tag, 'blockUser failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> unblockUser({
    required String myUid,
    required String otherUid,
  }) async {
    final batch = _db.batch();
    batch.delete(
      _db.collection(_users).doc(myUid).collection(_blocks).doc(otherUid),
    );
    batch.delete(
      _db
          .collection(_users)
          .doc(otherUid)
          .collection(_blockedBy)
          .doc(myUid),
    );
    await batch.commit();
    AppLogger.i(_tag, 'unblock($myUid → $otherUid) ok');
  }

  Future<bool> didIBlock({
    required String myUid,
    required String otherUid,
  }) async {
    final s = await _db
        .collection(_users)
        .doc(myUid)
        .collection(_blocks)
        .doc(otherUid)
        .get();
    return s.exists;
  }

  Future<bool> amIBlockedBy({
    required String myUid,
    required String otherUid,
  }) async {
    final s = await _db
        .collection(_users)
        .doc(myUid)
        .collection(_blockedBy)
        .doc(otherUid)
        .get();
    return s.exists;
  }

  Stream<Set<String>> watchBlockedUids(String myUid) {
    return _db
        .collection(_users)
        .doc(myUid)
        .collection(_blocks)
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
  }

  Stream<Set<String>> watchBlockedByUids(String myUid) {
    return _db
        .collection(_users)
        .doc(myUid)
        .collection(_blockedBy)
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
  }

  Stream<Set<String>> watchHiddenUids(String myUid) {
    final controller = StreamController<Set<String>>.broadcast();
    Set<String> a = {};
    Set<String> b = {};
    bool gotA = false;
    bool gotB = false;

    StreamSubscription? subA;
    StreamSubscription? subB;

    void emit() {
      if (gotA || gotB) controller.add({...a, ...b});
    }

    subA = watchBlockedUids(myUid).listen((s) {
      a = s;
      gotA = true;
      emit();
    });
    subB = watchBlockedByUids(myUid).listen((s) {
      b = s;
      gotB = true;
      emit();
    });

    controller.onCancel = () {
      subA?.cancel();
      subB?.cancel();
    };

    return controller.stream;
  }

  Future<Set<String>> fetchHiddenUids(String myUid) async {
    final blocks = await _db
        .collection(_users)
        .doc(myUid)
        .collection(_blocks)
        .get();
    final blockedBy = await _db
        .collection(_users)
        .doc(myUid)
        .collection(_blockedBy)
        .get();
    return {
      ...blocks.docs.map((d) => d.id),
      ...blockedBy.docs.map((d) => d.id),
    };
  }

  /// Порог предупреждений за NSFW-фото до автобана.
  static const int nsfwBanThreshold = 3;

  /// Жалоба на конкретное сообщение в чате. Сохраняется в ту же коллекцию
  /// `reports`, что и жалобы на пользователей, но с привязкой к сообщению.
  Future<void> reportMessage({
    required String reporterUid,
    required String reportedUid,
    required String chatId,
    required String messageId,
    String? messageText,
  }) async {
    await _db.collection(_reports).add({
      'reporterUid': reporterUid,
      'reportedUid': reportedUid,
      'reason': 'inappropriate_message',
      'type': 'message',
      'chatId': chatId,
      'messageId': messageId,
      if (messageText != null && messageText.trim().isNotEmpty)
        'messageText': messageText.trim(),
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Журнал событий модерации изображений — виден в админ-панели.
  Future<void> logImageModeration({
    required String uid,
    required String source, // 'client' | 'server'
    String? category,
    String? reason,
    bool banned = false,
  }) async {
    try {
      await _db.collection('moderation_logs').add({
        'uid': uid,
        'source': source,
        'category': category,
        'reason': reason,
        'banned': banned,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      AppLogger.w(_tag, 'logImageModeration failed: $e');
    }
  }

  /// Фиксирует предупреждение за попытку загрузить запрещённое фото.
  /// Возвращает true, если после этого аккаунт автоматически забанен на 48 ч.
  /// Счётчик и бан пишутся в собственный документ пользователя (правила это
  /// разрешают), поэтому работает без бэкенда.
  Future<bool> registerNsfwWarn(String uid) async {
    try {
      final ref = _db.collection(_users).doc(uid);
      return await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        final warns =
            ((snap.data()?['nsfwWarns'] as num?)?.toInt() ?? 0) + 1;
        final data = <String, dynamic>{'nsfwWarns': warns};
        var banned = false;
        if (warns >= nsfwBanThreshold) {
          final until = DateTime.now().add(const Duration(hours: 48));
          data['bannedUntil'] = Timestamp.fromDate(until);
          data['banReason'] =
              'Повторные попытки загрузить запрещённые изображения';
          data['nsfwWarns'] = 0; // сбрасываем после бана
          banned = true;
        }
        tx.set(ref, data, SetOptions(merge: true));
        return banned;
      });
    } catch (e) {
      AppLogger.w(_tag, 'registerNsfwWarn failed: $e');
      return false;
    }
  }

  Future<void> reportUser({
    required String reporterUid,
    required String reportedUid,
    required ReportReason reason,
    String? comment,
  }) async {
    if (reporterUid == reportedUid) {
      throw ArgumentError('Нельзя пожаловаться на себя');
    }
    await _db.collection(_reports).add({
      'reporterUid': reporterUid,
      'reportedUid': reportedUid,
      'reason': reason.raw,
      if (comment != null && comment.trim().isNotEmpty)
        'comment': comment.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'pending',
    });

    await _db.collection('notifications').add({
      'userId': reportedUid,
      'kind': 'report_received',
      'title': 'Spark',
      'body': 'На вас поступила жалоба (${reason.displayName}). '
          'Будьте вежливее с другими участниками.',
      'read': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Счётчик жалоб + теневой бан. Используем отдельный документ
    // report_counts/{uid} (доступен на запись любому авторизованному через
    // транзакцию-инкремент) — это обходит ограничение правил на запись в
    // чужой users/{uid} и не требует чтения защищённой коллекции reports.
    try {
      final ref = _db.collection(_reportCounts).doc(reportedUid);
      await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final count = ((snap.data()?['count'] as num?)?.toInt() ?? 0) + 1;
        tx.set(ref, {
          'count': count,
          // Теневой бан при большом числе жалоб: пользователь продолжает
          // пользоваться приложением, но не показывается другим в ленте.
          'shadowed': count >= _shadowBanThreshold,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } catch (e) {
      AppLogger.w(_tag, 'report count update failed: $e');
    }

    AppLogger.i(
        _tag, 'report($reporterUid → $reportedUid, ${reason.raw}) ok');
  }

  /// Сколько жалоб нужно для теневого бана.
  static const int _shadowBanThreshold = 5;
  static const String _reportCounts = 'report_counts';

  /// UID пользователей в теневом бане (исключаются из ленты).
  Future<Set<String>> fetchShadowBannedUids() async {
    try {
      final snap = await _db
          .collection(_reportCounts)
          .where('shadowed', isEqualTo: true)
          .get();
      return snap.docs.map((d) => d.id).toSet();
    } catch (e) {
      AppLogger.w(_tag, 'fetchShadowBannedUids failed: $e');
      return <String>{};
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReports({String? status}) {
    Query<Map<String, dynamic>> q = _db.collection(_reports);
    if (status != null && status != 'all') {
      q = q.where('status', isEqualTo: status);
    }
    q = q.orderBy('createdAt', descending: true);
    return q.snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReportsAgainst(String uid) {
    return _db
        .collection(_reports)
        .where('reportedUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReportsBy(String uid) {
    return _db
        .collection(_reports)
        .where('reporterUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Future<void> setReportStatus({
    required String reportId,
    required String status,
    String? moderatorUid,
    String? note,
  }) async {
    await _db.collection(_reports).doc(reportId).update({
      'status': status,
      if (moderatorUid != null) 'reviewedBy': moderatorUid,
      if (note != null && note.trim().isNotEmpty) 'reviewerNote': note.trim(),
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    AppLogger.i(_tag, 'report $reportId → $status');
  }

  Future<void> deleteReport(String reportId) async {
    await _db.collection(_reports).doc(reportId).delete();
    AppLogger.i(_tag, 'report $reportId deleted');
  }
}
