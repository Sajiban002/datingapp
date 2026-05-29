
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/chat_model.dart';
import 'package:dating_app/models/like_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/geo_utils.dart';
import 'package:firebase_auth/firebase_auth.dart' as auth;

class FirestoreService {
  static const String _tag = 'FirestoreService';

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _usersCollection = 'users';
  static const String _swipesCollection = 'swipes';
  static const String _likeRequestsCollection = 'like_requests';
  static const String _chatsCollection = 'chats';
  static const String _messagesCollection = 'messages';

  Future<void> createUserRecord(auth.User user, String name) async {
    final userRecord = UserModel(
      uid: user.uid,
      name: name,
      isProfileComplete: false,
      createdAt: DateTime.now(),
      lastActive: DateTime.now(),
    );
    await _db
        .collection(_usersCollection)
        .doc(user.uid)
        .set(userRecord.toFirestore(), SetOptions(merge: true));
  }

  Future<UserModel?> getUserProfile(String uid) async {
    try {
      final docSnapshot =
          await _db.collection(_usersCollection).doc(uid).get();
      if (docSnapshot.exists) return UserModel.fromFirestore(docSnapshot);
      return null;
    } catch (e, st) {
      AppLogger.e(_tag, 'getUserProfile($uid) failed',
          error: e, stackTrace: st);
      return null;
    }
  }

  Future<void> updateUserProfile(String uid, Map<String, dynamic> data) async {
    await _db.collection(_usersCollection).doc(uid).update(data);
  }

  Stream<UserModel> getUserProfileStream(String userId) {
    return _db
        .collection(_usersCollection)
        .doc(userId)
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists) {
        throw StateError('Профиль с id $userId не найден');
      }
      return UserModel.fromFirestore(snapshot);
    }).handleError((e, st) {
      AppLogger.w(_tag, 'getUserProfileStream error: $e');
    }, test: _isPermissionError);
  }

  static bool _isPermissionError(dynamic e) {
    final s = e.toString().toLowerCase();
    return s.contains('permission-denied') ||
        s.contains('insufficient permissions');
  }

  Future<void> updateUserAvatar(String userId, String avatarUrl) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(userId)
          .update({'avatarUrl': avatarUrl});
    } catch (e, st) {
      AppLogger.e(_tag, 'updateUserAvatar failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> updateUserCoverImage(String userId, String coverUrl) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(userId)
          .update({'coverImageUrl': coverUrl});
    } catch (e, st) {
      AppLogger.e(_tag, 'updateUserCoverImage failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> addPhotoToAlbum(String userId, String photoUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'photoAlbum': FieldValue.arrayUnion([photoUrl]),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'addPhotoToAlbum failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> removePhotoFromAlbum(String userId, String photoUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'photoAlbum': FieldValue.arrayRemove([photoUrl]),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'removePhotoFromAlbum failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> updateUserAbout(String userId, String about) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(userId)
          .update({'about': about});
    } catch (e, st) {
      AppLogger.e(_tag, 'updateUserAbout failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> addFavoriteAlbum(String userId, FavoriteAlbum album) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'favoriteAlbums': FieldValue.arrayUnion([album.toMap()]),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'addFavoriteAlbum failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> removeFavoriteAlbum(
      String userId, FavoriteAlbum album) async {
    try {
      final snap =
          await _db.collection(_usersCollection).doc(userId).get();
      final data = snap.data();
      if (data == null) return;
      final list = (data['favoriteAlbums'] as List?) ?? const [];
      final filtered = list
          .whereType<Map>()
          .where((m) =>
              FavoriteAlbum.fromMap(Map<String, dynamic>.from(m)).key !=
              album.key)
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      await _db.collection(_usersCollection).doc(userId).update({
        'favoriteAlbums': filtered,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'removeFavoriteAlbum failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Лента кандидатов, отсортированная по алгоритму подбора SPARK.
  ///
  /// Вместо «сначала верифицированные, остальные как попало» каждая анкета
  /// получает скоринг 0..100 по взвешенной формуле (см. [_scoreProfile]) и
  /// лента сортируется по убыванию совместимости.
  ///
  /// [me] — профиль текущего пользователя; если не передан, подгружается.
  Future<List<UserModel>> getProfilesForSwipe(
    String currentUserId, {
    bool verifiedOnly = false,
    String? gender,
    UserModel? me,
  }) async {
    try {
      me ??= await getUserProfile(currentUserId);

      final swipesSnapshot = await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .get();
      final swipedUserIds =
          swipesSnapshot.docs.map((doc) => doc.id).toSet();

      final hidden =
          await ModerationService().fetchHiddenUids(currentUserId);

      // Кто уже лайкнул меня — таким даём буст (взаимный интерес).
      final likedMeUids = await _fetchIncomingLikeSenderIds(currentUserId);

      Query<Map<String, dynamic>> q = _db.collection(_usersCollection);
      if (verifiedOnly) {
        q = q.where('isVerified', isEqualTo: true);
      }
      if (gender != null) {
        q = q.where('gender', isEqualTo: gender);
      }
      final usersSnapshot = await q.limit(150).get();

      final scored = <_ScoredProfile>[];
      final rng = math.Random();
      for (final doc in usersSnapshot.docs) {
        if (doc.id == currentUserId) continue;
        if (swipedUserIds.contains(doc.id)) continue;
        if (hidden.contains(doc.id)) continue;

        final data = doc.data();
        final name = (data['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) continue;

        final privacy = data['privacy'];
        if (privacy is Map && privacy['hideFromCards'] == true) continue;

        if (data['bannedUntil'] is Timestamp) {
          final until = (data['bannedUntil'] as Timestamp).toDate();
          if (until.isAfter(DateTime.now())) continue;
        }

        final candidate = UserModel.fromFirestore(doc);
        final score = _scoreProfile(
          me: me,
          other: candidate,
          likedMe: likedMeUids.contains(candidate.uid),
          // Небольшой «разведочный» шум, чтобы лента не была идентичной
          // при каждом обновлении и более слабые анкеты тоже всплывали.
          jitter: (rng.nextDouble() * 2 - 1) * 4,
        );
        scored.add(_ScoredProfile(candidate, score));
      }

      scored.sort((a, b) => b.score.compareTo(a.score));

      AppLogger.i(_tag,
          'getProfilesForSwipe(verifiedOnly=$verifiedOnly, gender=$gender) → ${scored.length} (scored)');
      return scored.map((e) => e.user).toList();
    } catch (e, st) {
      AppLogger.e(_tag, 'getProfilesForSwipe failed',
          error: e, stackTrace: st);
      return <UserModel>[];
    }
  }

  /// ID пользователей, у которых есть pending-лайк в мою сторону.
  Future<Set<String>> _fetchIncomingLikeSenderIds(String myUid) async {
    try {
      final snap = await _db
          .collection(_likeRequestsCollection)
          .where('receiverId', isEqualTo: myUid)
          .where('status', isEqualTo: 'pending')
          .get();
      return snap.docs
          .map((d) => (d.data()['senderId'] as String?) ?? '')
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (e) {
      AppLogger.w(_tag, 'fetchIncomingLikeSenderIds failed: $e');
      return <String>{};
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // АЛГОРИТМ ПОДБОРА SPARK
  //
  // Итоговый Score (0..100) = 100 × Σ(wᵢ × Mᵢ) + jitter, где Σwᵢ = 1.0.
  //
  //   M_geo (0.22)  — близость по геолокации, плавное затухание exp(-d/25 км).
  //   M_age (0.18)  — совпадение возраста, гауссиана σ=5 лет.
  //   M_music(0.15) — общий вкус: Жаккар по любимым альбомам Last.fm.
  //   M_act (0.12)  — свежесть активности (онлайн/сегодня/неделя/месяц).
  //   M_ver (0.10)  — верификация: 1.0 если подтверждён, иначе 0.5.
  //   M_full(0.13)  — заполненность анкеты (фото, о себе, альбомы, город).
  //   M_like(0.10)  — взаимный интерес: 1.0 если уже лайкнул меня.
  // ──────────────────────────────────────────────────────────────────
  static const double _wGeo = 0.22;
  static const double _wAge = 0.18;
  static const double _wMusic = 0.15;
  static const double _wActivity = 0.12;
  static const double _wVerify = 0.10;
  static const double _wComplete = 0.13;
  static const double _wMutual = 0.10;

  double _scoreProfile({
    required UserModel? me,
    required UserModel other,
    required bool likedMe,
    double jitter = 0,
  }) {
    final mGeo = _geoScore(me?.location, other.location);
    final mAge = _ageScore(me?.age, other.age);
    final mMusic = _musicScore(me?.favoriteAlbums, other.favoriteAlbums);
    final mAct = _activityScore(other);
    final mVer = other.hasVerificationBadge ? 1.0 : 0.5;
    final mFull = _completenessScore(other);
    final mLike = likedMe ? 1.0 : 0.0;

    final weighted = _wGeo * mGeo +
        _wAge * mAge +
        _wMusic * mMusic +
        _wActivity * mAct +
        _wVerify * mVer +
        _wComplete * mFull +
        _wMutual * mLike;

    return (weighted * 100 + jitter).clamp(0.0, 100.0);
  }

  /// Плавное затухание по расстоянию. Нет координат у кого-то → нейтрально 0.5.
  double _geoScore(GeoPoint? a, GeoPoint? b) {
    if (a == null || b == null) return 0.5;
    final d = GeoUtils.distanceKm(
        a.latitude, a.longitude, b.latitude, b.longitude);
    return math.exp(-d / 25.0).clamp(0.0, 1.0);
  }

  /// Гауссиана по разнице возраста (σ = 5 лет). Нет возраста → нейтрально 0.5.
  double _ageScore(int? myAge, int? theirAge) {
    if (myAge == null || theirAge == null) return 0.5;
    final diff = (myAge - theirAge).abs();
    const sigma = 5.0;
    return math.exp(-(diff * diff) / (2 * sigma * sigma));
  }

  /// Коэффициент Жаккара по любимым альбомам: |∩| / |∪|.
  double _musicScore(List<FavoriteAlbum>? mine, List<FavoriteAlbum>? theirs) {
    if (mine == null || mine.isEmpty || theirs == null || theirs.isEmpty) {
      return 0.0;
    }
    final a = mine.map((e) => e.key).toSet();
    final b = theirs.map((e) => e.key).toSet();
    final inter = a.intersection(b).length;
    final union = a.union(b).length;
    if (union == 0) return 0.0;
    return inter / union;
  }

  /// Свежесть активности пользователя.
  double _activityScore(UserModel u) {
    if (u.isOnline) return 1.0;
    final last = u.lastActive;
    if (last == null) return 0.1;
    final ago = DateTime.now().difference(last);
    if (ago < const Duration(hours: 24)) return 0.7;
    if (ago < const Duration(days: 7)) return 0.4;
    if (ago < const Duration(days: 30)) return 0.15;
    return 0.0;
  }

  /// Насколько заполнена анкета: доля выполненных пунктов.
  double _completenessScore(UserModel u) {
    var got = 0;
    const total = 5;
    if ((u.avatarUrl ?? '').isNotEmpty) got++;
    if ((u.about ?? '').trim().length >= 10) got++;
    if ((u.photoAlbum?.length ?? 0) >= 2) got++;
    if ((u.favoriteAlbums?.isNotEmpty ?? false)) got++;
    if ((u.city ?? '').isNotEmpty) got++;
    return got / total;
  }

  Future<List<NearbyProfile>> getNearbyProfiles(
    String currentUserId, {
    required double myLat,
    required double myLng,
    required double radiusKm,
    String? gender,
  }) async {
    try {
      final swipesSnapshot = await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .get();
      final swipedUserIds =
          swipesSnapshot.docs.map((doc) => doc.id).toSet();

      final hidden =
          await ModerationService().fetchHiddenUids(currentUserId);

      Query<Map<String, dynamic>> q = _db
          .collection(_usersCollection)
          .where('isProfileComplete', isEqualTo: true)
          .where('showNearby', isEqualTo: true);
      if (gender != null) {
        q = q.where('gender', isEqualTo: gender);
      }
      final usersSnapshot = await q.limit(200).get();

      final result = <NearbyProfile>[];
      for (final doc in usersSnapshot.docs) {
        if (doc.id == currentUserId) continue;
        if (swipedUserIds.contains(doc.id)) continue;
        if (hidden.contains(doc.id)) continue;

        final data = doc.data();
        final loc = data['location'];
        if (loc is! GeoPoint) continue;

        final km = GeoUtils.distanceKm(
          myLat,
          myLng,
          loc.latitude,
          loc.longitude,
        );
        if (km > radiusKm) continue;

        result.add(NearbyProfile(
          user: UserModel.fromFirestore(doc),
          distanceKm: km,
        ));
      }

      result.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      AppLogger.i(_tag,
          'getNearbyProfiles(r=$radiusKm, gender=$gender) → ${result.length}');
      return result;
    } catch (e, st) {
      AppLogger.e(_tag, 'getNearbyProfiles failed',
          error: e, stackTrace: st);
      return <NearbyProfile>[];
    }
  }

  Future<void> setNearbyOptIn({
    required String uid,
    required bool optIn,
    double? latitude,
    double? longitude,
    String? city,
  }) async {
    final data = <String, dynamic>{
      'showNearby': optIn,
    };
    if (latitude != null && longitude != null) {
      data['location'] = GeoPoint(latitude, longitude);
    }
    if (city != null && city.isNotEmpty) {
      data['city'] = city;
    }
    await _db.collection(_usersCollection).doc(uid).set(
          data,
          SetOptions(merge: true),
        );
  }

  Future<void> recordSwipe(
    String currentUserId,
    String swipedUserId,
    bool isLiked, {
    bool isSuperLiked = false,
  }) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .doc(swipedUserId)
          .set({
        'isLiked': isLiked,
        'isSuperLiked': isSuperLiked,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'recordSwipe failed', error: e, stackTrace: st);
    }
  }

  /// Отмена последнего свайпа: удаляем запись свайпа и (если был лайк)
  /// отзываем pending-заявку, чтобы анкета снова появилась в ленте.
  Future<void> undoSwipe(String currentUserId, String swipedUserId) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .doc(swipedUserId)
          .delete();
    } catch (e) {
      AppLogger.w(_tag, 'undoSwipe: delete swipe failed: $e');
    }
    try {
      final likes = await _db
          .collection(_likeRequestsCollection)
          .where('senderId', isEqualTo: currentUserId)
          .where('receiverId', isEqualTo: swipedUserId)
          .where('status', isEqualTo: 'pending')
          .get();
      for (final doc in likes.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      AppLogger.w(_tag, 'undoSwipe: cancel like failed: $e');
    }
  }

  Future<void> sendLikeRequest(String senderId, String receiverId) async {
    try {
      final existing = await _db
          .collection(_likeRequestsCollection)
          .where('senderId', isEqualTo: senderId)
          .where('receiverId', isEqualTo: receiverId)
          .limit(1)
          .get();

      if (existing.docs.isEmpty) {
        await _db.collection(_likeRequestsCollection).add({
          'senderId': senderId,
          'receiverId': receiverId,
          'status': 'pending',
          'timestamp': FieldValue.serverTimestamp(),
        });

        // Drop a notification doc so the receiver gets a top banner.
        try {
          final sender = await getUserProfile(senderId);
          await _db.collection('notifications').add({
            'userId': receiverId,
            'kind': 'like_received',
            'fromUid': senderId,
            'title': sender?.name ?? 'Кто-то лайкнул вас',
            'body': 'Поставил(а) вам лайк — посмотрите анкету',
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {
          // Best-effort — like itself succeeded.
        }

        AppLogger.i(_tag, 'sendLikeRequest: $senderId → $receiverId');
      } else {
        AppLogger.w(_tag, 'sendLikeRequest: уже существует');
      }
    } catch (e, st) {
      AppLogger.e(_tag, 'sendLikeRequest failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Stream<List<LikeRequestModel>> getIncomingLikeRequestsStream(
      String receiverId) {
    return _db
        .collection(_likeRequestsCollection)
        .where('receiverId', isEqualTo: receiverId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .asyncMap((snapshot) async {
      final requests = <LikeRequestModel>[];
      for (final doc in snapshot.docs) {
        try {
          final data = doc.data();
          final senderId = data['senderId'] as String?;
          if (senderId == null || senderId.isEmpty) continue;

          final senderProfile = await getUserProfile(senderId);
          if (senderProfile == null) continue;

          requests.add(LikeRequestModel.fromFirestore(
              doc, senderProfile.toFirestore()));
        } catch (e, st) {
          AppLogger.e(_tag, 'parse like-request failed',
              error: e, stackTrace: st);
        }
      }
      requests.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return requests;
    }).handleError((e, st) {
      AppLogger.w(_tag, 'incomingLikeRequests error: $e');
    }, test: _isPermissionError);
  }

  Future<void> acceptLikeRequest(
      String requestId, String senderId, String receiverId) async {
    try {
      final chatRef = await _db.collection(_chatsCollection).add({
        'participants': [senderId, receiverId],
        'lastMessage': 'Начните общение!',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': {senderId: 0, receiverId: 0},
        'createdAt': FieldValue.serverTimestamp(),
      });

      final senderData = await getUserProfile(senderId);
      final receiverData = await getUserProfile(receiverId);

      await chatRef.update({
        'participantsData': {
          senderId: {
            'name': senderData?.name ?? 'Пользователь',
            'avatarUrl': senderData?.avatarUrl ?? '',
          },
          receiverId: {
            'name': receiverData?.name ?? 'Пользователь',
            'avatarUrl': receiverData?.avatarUrl ?? '',
          },
        },
      });

      await _db
          .collection(_likeRequestsCollection)
          .doc(requestId)
          .delete();

      AppLogger.i(_tag, 'acceptLikeRequest → chat ${chatRef.id}');
    } catch (e, st) {
      AppLogger.e(_tag, 'acceptLikeRequest failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<String> getOrCreateOneOnOneChat({
    required String myUid,
    required String otherUid,
  }) async {
    final snap = await _db
        .collection(_chatsCollection)
        .where('participants', arrayContains: myUid)
        .get();
    for (final d in snap.docs) {
      final parts = (d.data()['participants'] as List?) ?? const [];
      if (parts.length == 2 && parts.contains(otherUid)) {
        return d.id;
      }
    }

    final me = await getUserProfile(myUid);
    final them = await getUserProfile(otherUid);
    final ref = await _db.collection(_chatsCollection).add({
      'participants': [myUid, otherUid],
      'lastMessage': 'Начните общение!',
      'lastMessageTimestamp': FieldValue.serverTimestamp(),
      'unreadCount': {myUid: 0, otherUid: 0},
      'createdAt': FieldValue.serverTimestamp(),
      'participantsData': {
        myUid: {
          'name': me?.name ?? 'Пользователь',
          'avatarUrl': me?.avatarUrl ?? '',
        },
        otherUid: {
          'name': them?.name ?? 'Пользователь',
          'avatarUrl': them?.avatarUrl ?? '',
        },
      },
    });
    return ref.id;
  }

  Future<void> declineLikeRequest(String requestId) async {
    try {
      await _db
          .collection(_likeRequestsCollection)
          .doc(requestId)
          .delete();
      AppLogger.i(_tag, 'declineLikeRequest $requestId');
    } catch (e, st) {
      AppLogger.e(_tag, 'declineLikeRequest failed',
          error: e, stackTrace: st);
    }
  }

  Stream<List<ChatModel>> getChatsStream(String userId) {
    return _db
        .collection(_chatsCollection)
        .where('participants', arrayContains: userId)
        .snapshots()
        .map((snapshot) {
      final chats = snapshot.docs.map(ChatModel.fromFirestore).toList();
      chats.sort(
        (a, b) => b.lastMessageTimestamp.compareTo(a.lastMessageTimestamp),
      );
      return chats;
    }).handleError((e, st) {
      AppLogger.w(_tag, 'chats stream error: $e');
    }, test: _isPermissionError);
  }

  Stream<List<MessageModel>> getMessagesStream(String chatId) {
    return _db
        .collection(_chatsCollection)
        .doc(chatId)
        .collection(_messagesCollection)
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MessageModel.fromFirestore(doc))
            .toList())
        .handleError((e, st) {
      AppLogger.w(_tag, 'messages stream error: $e');
    }, test: _isPermissionError);
  }

  Future<void> sendImageMessage({
    required String chatId,
    required String senderId,
    required String imageUrl,
  }) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      if (!chatDoc.exists) throw Exception('Чат не найден');

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': '',
        'imageUrl': imageUrl,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final unread = Map<String, int>.from(chatData['unreadCount'] ?? {});
      unread[receiverId] = (unread[receiverId] ?? 0) + 1;
      unread[senderId] = 0;

      await chatRef.update({
        'lastMessage': '📷 Фото',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': unread,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendImageMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
    required String currentUserId,
  }) async {
    try {
      final ref = _db
          .collection(_chatsCollection)
          .doc(chatId)
          .collection(_messagesCollection)
          .doc(messageId);
      final snap = await ref.get();
      if (!snap.exists) return;
      final data = snap.data()!;
      if (data['senderId'] != currentUserId) {
        throw Exception('Можно удалять только свои сообщения');
      }
      await ref.update({
        'deleted': true,
        'text': '',
        'voiceUrl': null,
        'stickerUrl': null,
        'videoNoteUrl': null,
        'imageUrl': null,
        'deletedAt': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'deleteMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendMessage(
      String chatId, String senderId, String text) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      if (!chatDoc.exists) throw Exception('Чат не найден');

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': text,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final unread = Map<String, int>.from(chatData['unreadCount'] ?? {});
      unread[receiverId] = (unread[receiverId] ?? 0) + 1;
      unread[senderId] = 0;

      await chatRef.update({
        'lastMessage':
            text.length > 50 ? '${text.substring(0, 50)}...' : text,
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': unread,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendSticker({
    required String chatId,
    required String senderId,
    required String stickerUrl,
  }) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      if (!chatDoc.exists) throw Exception('Чат не найден');

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': '',
        'stickerUrl': stickerUrl,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final unread = Map<String, int>.from(chatData['unreadCount'] ?? {});
      unread[receiverId] = (unread[receiverId] ?? 0) + 1;
      unread[senderId] = 0;

      await chatRef.update({
        'lastMessage': 'Стикер',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': unread,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendSticker failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendVoiceMessage({
    required String chatId,
    required String senderId,
    required String voiceUrl,
    required int durationMs,
  }) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      if (!chatDoc.exists) throw Exception('Чат не найден');

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': '',
        'voiceUrl': voiceUrl,
        'voiceDurationMs': durationMs,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final unread = Map<String, int>.from(chatData['unreadCount'] ?? {});
      unread[receiverId] = (unread[receiverId] ?? 0) + 1;
      unread[senderId] = 0;

      await chatRef.update({
        'lastMessage': '🎤 Голосовое сообщение',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': unread,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendVoiceMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendVideoNote({
    required String chatId,
    required String senderId,
    required String videoUrl,
    required int durationMs,
    String? thumbUrl,
  }) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      if (!chatDoc.exists) throw Exception('Чат не найден');

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': '',
        'videoNoteUrl': videoUrl,
        'videoNoteDurationMs': durationMs,
        if (thumbUrl != null) 'videoNoteThumbUrl': thumbUrl,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final unread = Map<String, int>.from(chatData['unreadCount'] ?? {});
      unread[receiverId] = (unread[receiverId] ?? 0) + 1;
      unread[senderId] = 0;

      await chatRef.update({
        'lastMessage': '🎥 Видео-кружок',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': unread,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendVideoNote failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> markMessagesAsRead(String chatId, String userId) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final messagesSnapshot = await chatRef
          .collection(_messagesCollection)
          .where('isRead', isEqualTo: false)
          .get();

      final batch = _db.batch();
      for (final doc in messagesSnapshot.docs) {
        if (doc.data()['senderId'] != userId) {
          batch.update(doc.reference, {'isRead': true});
        }
      }
      await batch.commit();

      final chatDoc = await chatRef.get();
      if (chatDoc.exists) {
        final unread =
            Map<String, int>.from(chatDoc.data()!['unreadCount'] ?? {});
        unread[userId] = 0;
        await chatRef.update({'unreadCount': unread});
      }
    } catch (e, st) {
      AppLogger.e(_tag, 'markMessagesAsRead failed',
          error: e, stackTrace: st);
    }
  }

  Future<List<UserModel>> getAllUsersWithLocation(String currentUserId) async {
    try {
      final querySnapshot = await _db
          .collection(_usersCollection)
          .where('location', isNotEqualTo: null)
          .get();
      return querySnapshot.docs
          .map((doc) => UserModel.fromFirestore(doc))
          .where((user) => user.uid != currentUserId)
          .toList();
    } catch (e, st) {
      AppLogger.e(_tag, 'getAllUsersWithLocation failed',
          error: e, stackTrace: st);
      return <UserModel>[];
    }
  }
}

class NearbyProfile {
  final UserModel user;
  final double distanceKm;
  const NearbyProfile({required this.user, required this.distanceKm});
}

/// Кандидат вместе с рассчитанным баллом совместимости (для сортировки ленты).
class _ScoredProfile {
  final UserModel user;
  final double score;
  const _ScoredProfile(this.user, this.score);
}
