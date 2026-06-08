import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/friend_request_model.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/utils/app_logger.dart';

/// Достигнут лимит друзей текущего тарифа.
class FriendLimitException implements Exception {
  FriendLimitException(this.limit);
  final int limit;
  @override
  String toString() =>
      'Достигнут лимит друзей ($limit). Оформите подписку, чтобы добавить больше.';
}

class FriendsService {
  static const String _tag = 'FriendsService';
  static const String _requests = 'friend_requests';
  static const String _users = 'users';
  static const String _friendsSub = 'friends';
  static const String _notifications = 'notifications';

  final FirebaseFirestore _db;
  FriendsService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  /// Текущее число друзей пользователя.
  Future<int> friendCount(String uid) async {
    final agg = await _db
        .collection(_users)
        .doc(uid)
        .collection(_friendsSub)
        .count()
        .get();
    return agg.count ?? 0;
  }

  /// Бросает [FriendLimitException], если у [uid] достигнут лимит тарифа.
  Future<void> _ensureUnderFriendLimit(
      String uid, Entitlements ent) async {
    if (ent.unlimitedFriends) return;
    final count = await friendCount(uid);
    if (count >= ent.maxFriends) {
      throw FriendLimitException(ent.maxFriends);
    }
  }

  Future<void> sendRequest({
    required UserModel me,
    required String toUid,
  }) async {
    if (me.uid == toUid) {
      throw ArgumentError('Нельзя добавить самого себя');
    }

    // Лимит друзей по тарифу (free — 5, plus — 50, pro — без лимита).
    await _ensureUnderFriendLimit(me.uid, me.entitlements);

    final reqId = FriendRequest.idFor(fromUid: me.uid, toUid: toUid);
    final reverseId = FriendRequest.idFor(fromUid: toUid, toUid: me.uid);

    final ref = _db.collection(_requests).doc(reqId);
    final reverseRef = _db.collection(_requests).doc(reverseId);

    await _db.runTransaction((tx) async {
      final reverse = await tx.get(reverseRef);
      if (reverse.exists) {
        final s = FriendRequestStatusX.fromRaw(
            (reverse.data() ?? const {})['status'] as String?);
        if (s == FriendRequestStatus.pending) {
          throw StateError(
              'У вас уже есть входящая заявка от этого пользователя');
        }
        if (s == FriendRequestStatus.accepted) {
          throw StateError('Вы уже друзья');
        }
      }

      final existing = await tx.get(ref);
      if (existing.exists) {
        final s = FriendRequestStatusX.fromRaw(
            (existing.data() ?? const {})['status'] as String?);
        if (s == FriendRequestStatus.pending) return;
        if (s == FriendRequestStatus.accepted) {
          throw StateError('Вы уже друзья');
        }
      }

      final req = FriendRequest(
        id: reqId,
        fromUid: me.uid,
        toUid: toUid,
        status: FriendRequestStatus.pending,
        createdAt: DateTime.now(),
        fromName: me.name,
        fromUsername: me.username,
        fromAvatarUrl: me.avatarUrl,
      );
      tx.set(ref, req.toFirestore());
    });
  }

  Future<void> cancelOutgoing({
    required String myUid,
    required String toUid,
  }) async {
    final reqId = FriendRequest.idFor(fromUid: myUid, toUid: toUid);
    await _db.collection(_requests).doc(reqId).update({
      'status': FriendRequestStatus.cancelled.raw,
      'respondedAt': FieldValue.serverTimestamp(),
    }).catchError((e, st) {
      AppLogger.w(_tag, 'cancelOutgoing failed: $e');
    });
  }

  Future<void> acceptRequest({
    required String myUid,
    required String fromUid,
  }) async {
    // Принимая заявку, пользователь сам получает нового друга — проверяем
    // его лимит по тарифу.
    final mySnap = await _db.collection(_users).doc(myUid).get();
    if (mySnap.exists) {
      await _ensureUnderFriendLimit(
          myUid, UserModel.fromFirestore(mySnap).entitlements);
    }

    final reqId = FriendRequest.idFor(fromUid: fromUid, toUid: myUid);
    final ref = _db.collection(_requests).doc(reqId);

    final myFriendDoc =
        _db.collection(_users).doc(myUid).collection(_friendsSub).doc(fromUid);
    final theirFriendDoc =
        _db.collection(_users).doc(fromUid).collection(_friendsSub).doc(myUid);

    // Без транзакции (оптимистичная блокировка по updateTime срывала commit
    // с failed-precondition на web). Проверяем заявку обычным чтением, затем
    // атомарно пишем пакетом (WriteBatch).
    final snap = await ref.get();
    if (!snap.exists) {
      throw StateError('Заявка не найдена');
    }
    final data = snap.data() ?? const {};
    final s = FriendRequestStatusX.fromRaw(data['status'] as String?);
    if (s != FriendRequestStatus.pending) {
      throw StateError('Заявка уже обработана');
    }
    if ((data['toUid'] as String?) != myUid) {
      throw StateError('Это не ваша заявка');
    }

    final now = FieldValue.serverTimestamp();
    final notifRef = _db.collection(_notifications).doc();

    final batch = _db.batch();
    batch.update(ref, {
      'status': FriendRequestStatus.accepted.raw,
      'respondedAt': now,
    });
    batch.set(myFriendDoc, {'uid': fromUid, 'since': now});
    batch.set(theirFriendDoc, {'uid': myUid, 'since': now});
    batch.set(notifRef, {
      'userId': fromUid,
      'kind': 'friend_request_accepted',
      'title': 'Заявка принята',
      'body': 'Теперь вы друзья.',
      'createdAt': now,
      'read': false,
      'meta': {
        'otherUid': myUid,
      },
    });
    await batch.commit();

    // Чат — best-effort: даже если не создался, заявка уже принята.
    try {
      await FirestoreService().getOrCreateOneOnOneChat(
        myUid: myUid,
        otherUid: fromUid,
      );
    } catch (e, st) {
      AppLogger.e(_tag, 'acceptRequest chat creation failed',
          error: e, stackTrace: st);
    }
  }

  Future<void> declineRequest({
    required String myUid,
    required String fromUid,
  }) async {
    final reqId = FriendRequest.idFor(fromUid: fromUid, toUid: myUid);
    await _db.collection(_requests).doc(reqId).update({
      'status': FriendRequestStatus.declined.raw,
      'respondedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeFriend({
    required String myUid,
    required String otherUid,
  }) async {
    final batch = _db.batch();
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
    final a = FriendRequest.idFor(fromUid: myUid, toUid: otherUid);
    final b = FriendRequest.idFor(fromUid: otherUid, toUid: myUid);
    batch.set(
      _db.collection(_requests).doc(a),
      {
        'status': FriendRequestStatus.cancelled.raw,
        'respondedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection(_requests).doc(b),
      {
        'status': FriendRequestStatus.cancelled.raw,
        'respondedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  Stream<List<FriendRequest>> watchIncoming(String myUid) {
    return _db
        .collection(_requests)
        .where('toUid', isEqualTo: myUid)
        .where('status', isEqualTo: FriendRequestStatus.pending.raw)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((q) => q.docs.map(FriendRequest.fromFirestore).toList());
  }

  Stream<List<FriendRequest>> watchOutgoing(String myUid) {
    return _db
        .collection(_requests)
        .where('fromUid', isEqualTo: myUid)
        .where('status', isEqualTo: FriendRequestStatus.pending.raw)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((q) => q.docs.map(FriendRequest.fromFirestore).toList());
  }

  Stream<List<String>> watchFriendUids(String myUid) {
    return _db
        .collection(_users)
        .doc(myUid)
        .collection(_friendsSub)
        .orderBy('since', descending: true)
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toList());
  }

  /// Пометить/снять друга в избранное (хранится на моей стороне).
  /// В избранное можно добавлять ТОЛЬКО существующих друзей: документ
  /// users/{myUid}/friends/{friendUid} существует лишь для друзей.
  Future<void> setFavorite({
    required String myUid,
    required String friendUid,
    required bool favorite,
  }) async {
    await _db
        .collection(_users)
        .doc(myUid)
        .collection(_friendsSub)
        .doc(friendUid)
        .set({'favorite': favorite}, SetOptions(merge: true));
  }

  /// Поток UID избранных друзей.
  Stream<Set<String>> watchFavoriteUids(String myUid) {
    return _db
        .collection(_users)
        .doc(myUid)
        .collection(_friendsSub)
        .where('favorite', isEqualTo: true)
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
  }

  Future<List<UserModel>> fetchFriends(List<String> uids) async {
    if (uids.isEmpty) return const [];
    final List<UserModel> result = [];
    for (var i = 0; i < uids.length; i += 30) {
      final chunk =
          uids.sublist(i, i + 30 > uids.length ? uids.length : i + 30);
      final snap = await _db
          .collection(_users)
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      final byId = {for (final d in snap.docs) d.id: d};
      for (final id in chunk) {
        final d = byId[id];
        if (d != null) result.add(UserModel.fromFirestore(d));
      }
    }
    return result;
  }

  Future<FriendshipState> friendshipState({
    required String myUid,
    required String otherUid,
  }) async {
    if (myUid == otherUid) return FriendshipState.self;

    final friendDoc = await _db
        .collection(_users)
        .doc(myUid)
        .collection(_friendsSub)
        .doc(otherUid)
        .get();
    if (friendDoc.exists) return FriendshipState.friends;

    final outId = FriendRequest.idFor(fromUid: myUid, toUid: otherUid);
    final outSnap = await _db.collection(_requests).doc(outId).get();
    if (outSnap.exists) {
      final s = FriendRequestStatusX.fromRaw(
          (outSnap.data() ?? const {})['status'] as String?);
      if (s == FriendRequestStatus.pending) {
        return FriendshipState.outgoingPending;
      }
    }

    final inId = FriendRequest.idFor(fromUid: otherUid, toUid: myUid);
    final inSnap = await _db.collection(_requests).doc(inId).get();
    if (inSnap.exists) {
      final s = FriendRequestStatusX.fromRaw(
          (inSnap.data() ?? const {})['status'] as String?);
      if (s == FriendRequestStatus.pending) {
        return FriendshipState.incomingPending;
      }
    }

    return FriendshipState.none;
  }

  Stream<FriendshipState> watchFriendshipState({
    required String myUid,
    required String otherUid,
  }) {
    if (myUid == otherUid) {
      return Stream<FriendshipState>.value(FriendshipState.self);
    }
    final controller = StreamController<FriendshipState>.broadcast();
    FriendshipState? lastEmitted;
    bool computing = false;
    bool pending = false;

    Future<void> recompute() async {
      if (computing) {
        pending = true;
        return;
      }
      computing = true;
      try {
        final s = await friendshipState(myUid: myUid, otherUid: otherUid);
        if (controller.isClosed) return;
        if (s != lastEmitted) {
          lastEmitted = s;
          controller.add(s);
        }
      } catch (e) {
        AppLogger.w(_tag, 'watchFriendshipState recompute: $e');
      } finally {
        computing = false;
        if (pending) {
          pending = false;
          unawaited(recompute());
        }
      }
    }

    final outId = FriendRequest.idFor(fromUid: myUid, toUid: otherUid);
    final inId = FriendRequest.idFor(fromUid: otherUid, toUid: myUid);
    final subs = <StreamSubscription>[
      _db
          .collection(_users)
          .doc(myUid)
          .collection(_friendsSub)
          .doc(otherUid)
          .snapshots()
          .listen((_) => recompute()),
      _db
          .collection(_requests)
          .doc(outId)
          .snapshots()
          .listen((_) => recompute()),
      _db
          .collection(_requests)
          .doc(inId)
          .snapshots()
          .listen((_) => recompute()),
    ];

    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
    };
    unawaited(recompute());

    return controller.stream;
  }
}
