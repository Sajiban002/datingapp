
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
          'После 3 жалоб аккаунт будет заблокирован на 48 часов.',
      'read': false,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final pending = await _db
        .collection(_reports)
        .where('reportedUid', isEqualTo: reportedUid)
        .where('status', isEqualTo: 'pending')
        .get();

    if (pending.docs.length >= 3) {
      final until = DateTime.now().add(const Duration(days: 2));
      await _db.collection(_users).doc(reportedUid).update({
        'bannedUntil': Timestamp.fromDate(until),
        'banReason': 'Получено 3+ жалоб от пользователей',
      });
      await _db.collection('notifications').add({
        'userId': reportedUid,
        'kind': 'banned',
        'title': 'Spark',
        'body':
            'Ваш аккаунт заблокирован на 48 часов из-за повторных жалоб.',
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    AppLogger.i(
        _tag, 'report($reporterUid → $reportedUid, ${reason.raw}) ok');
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
