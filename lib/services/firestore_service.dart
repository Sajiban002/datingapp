
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/album_layout.dart';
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

  /// Обновляет обложку «карточки» пользователя. [cardUrl] = null сбрасывает
  /// карточку на аватар по умолчанию. [animated] помечает GIF-обложку.
  Future<void> updateUserCard(
    String userId, {
    String? cardUrl,
    bool animated = false,
  }) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'cardImageUrl': cardUrl ?? FieldValue.delete(),
        'cardIsAnimated': cardUrl == null ? false : animated,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'updateUserCard failed', error: e, stackTrace: st);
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

  /// Сохраняет всю раскладку альбома из конструктора: одновременно
  /// обновляет `photoAlbum` (порядок URL — источник правды о фото) и
  /// `albumLayout` (размеры/порядок плиток для сетки).
  Future<void> saveAlbum(String userId, List<AlbumTile> tiles) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'photoAlbum': tiles.map((t) => t.url).toList(),
        'albumLayout': AlbumLayout.serialize(tiles),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'saveAlbum failed', error: e, stackTrace: st);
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

  Future<List<UserModel>> getProfilesForSwipe(
    String currentUserId, {
    bool verifiedOnly = false,
    String? gender,
    UserModel? me,
  }) async {
    try {
      me ??= await getUserProfile(currentUserId);

      final meDocSnap =
          await _db.collection(_usersCollection).doc(currentUserId).get();
      final myCountry = _normCountry(meDocSnap.data()?['country']);
      // Мои координаты — нужны для «приграничного» подбора по близости.
      final myLoc = me?.location ?? (meDocSnap.data()?['location'] as GeoPoint?);

      final swipesSnapshot = await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .get();
      final swipedUserIds =
          swipesSnapshot.docs.map((doc) => doc.id).toSet();

      final mod = ModerationService();
      final hidden = await mod.fetchHiddenUids(currentUserId);
      final shadowed = await mod.fetchShadowBannedUids();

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
        if (shadowed.contains(doc.id)) continue;

        final data = doc.data();
        // Незавершённые анкеты (регистрация без настройки профиля)
        // в ленту не попадают.
        if (data['isProfileComplete'] != true) continue;

        final name = (data['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) continue;

        final privacy = data['privacy'];
        if (privacy is Map && privacy['hideFromCards'] == true) continue;

        if (data['bannedUntil'] is Timestamp) {
          final until = (data['bannedUntil'] as Timestamp).toDate();
          if (until.isAfter(DateTime.now())) continue;
        }

        // Умный гео-подбор: показываем (а) людей своей страны и
        // (б) близких по координатам даже из соседней страны — например
        // Актобе ↔ Оренбург. Если человек один в своей стране и рядом
        // никого нет (напр. одинокий юзер из Нидерландов) — лента будет
        // пустой, и это ожидаемо.
        if (!_geoEligible(myCountry, myLoc, data)) continue;

        final candidate = UserModel.fromFirestore(doc);
        final score = _scoreProfile(
          me: me,
          other: candidate,
          likedMe: likedMeUids.contains(candidate.uid),
          rng: rng,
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


  static const Map<String, double> _basePrior = {
    'geo': 0.22,
    'age': 0.20,
    'music': 0.18, 
    'activity': 0.10,
    'verify': 0.08,
    'complete': 0.12,
    'mutual': 0.10, 
  };

  double _scoreProfile({
    required UserModel? me,
    required UserModel other,
    required bool likedMe,
    required math.Random rng,
  }) {
    final metrics = <String, double>{
      'geo': _geoScore(me?.location, other.location),
      'age': _ageScore(me?.age, other.age),
      'music': _musicScore(me?.favoriteAlbums, other.favoriteAlbums),
      'activity': _activityScore(other),
      'verify': other.hasVerificationBadge ? 1.0 : 0.5,
      'complete': _completenessScore(other),
      'mutual': likedMe ? 1.0 : 0.0,
    };

    final weights = _personalWeights(me?.taste ?? const {});
    double affinity = 0;
    weights.forEach((k, w) => affinity += w * (metrics[k] ?? 0));
    affinity = affinity.clamp(0.0, 1.0);

    final freshness = _freshness(other);
    final swipes = me?.swipeCount ?? 0;
    final eps = 0.35 / (1 + swipes / 40.0);
    final exploration = 1 + (rng.nextDouble() * 2 - 1) * eps;

    final score = 100 * affinity * freshness * exploration;

    final musicMetric = metrics['music'] ?? 0;
    if ((me?.favoriteAlbums?.isNotEmpty ?? false) && musicMetric > 0) {
      return (score + 40 * musicMetric).clamp(0.0, 100.0);
    }
    return score.clamp(0.0, 100.0);
  }

  Map<String, double> _personalWeights(Map<String, double> taste) {
    const lambda = 0.6;
    final raw = <String, double>{};
    double sum = 0;
    _basePrior.forEach((k, prior) {
      final learned = taste[k] ?? 0.5;
      var w = prior * (1 + lambda * (learned - 0.5) * 2); // приор ± λ
      if (w < 0.01) w = 0.01;
      raw[k] = w;
      sum += w;
    });
    if (sum <= 0) return _basePrior;
    return raw.map((k, v) => MapEntry(k, v / sum));
  }

  double _freshness(UserModel u) {
    final created = u.createdAt;
    if (created == null) return 1.0;
    final days = DateTime.now().difference(created).inHours / 24.0;
    if (days < 0) return 1.0;
    return 1 + 0.3 * math.exp(-days / 5.0);
  }

  double _geoScore(GeoPoint? a, GeoPoint? b) {
    if (a == null || b == null) return 0.5;
    final d = GeoUtils.distanceKm(
        a.latitude, a.longitude, b.latitude, b.longitude);
    return math.exp(-d / 25.0).clamp(0.0, 1.0);
  }

  double _ageScore(int? myAge, int? theirAge) {
    if (myAge == null || theirAge == null) return 0.5;
    final diff = (myAge - theirAge).abs();
    const sigma = 5.0;
    return math.exp(-(diff * diff) / (2 * sigma * sigma));
  }

  double _musicScore(List<FavoriteAlbum>? mine, List<FavoriteAlbum>? theirs) {
    if (mine == null || mine.isEmpty || theirs == null || theirs.isEmpty) {
      return 0.0;
    }
    double jaccard(Set<String> a, Set<String> b) {
      if (a.isEmpty || b.isEmpty) return 0.0;
      final u = a.union(b).length;
      return u == 0 ? 0.0 : a.intersection(b).length / u;
    }
    // Совпадение по трём сигналам: альбом (название), исполнитель и жанр.
    final albumsA = mine.map((e) => e.key).toSet();
    final albumsB = theirs.map((e) => e.key).toSet();
    final artistsA = mine.map((e) => e.artist.toLowerCase().trim()).toSet();
    final artistsB = theirs.map((e) => e.artist.toLowerCase().trim()).toSet();
    final genresA = mine.expand((e) => e.genres).toSet();
    final genresB = theirs.expand((e) => e.genres).toSet();

    final albumScore = jaccard(albumsA, albumsB);
    final artistScore = jaccard(artistsA, artistsB);
    final genreScore = jaccard(genresA, genresB);

    // Если у кого-то нет жанров (старые записи) — вес жанра переносим на
    // альбом/исполнителя, чтобы оценка не занижалась.
    final hasGenres = genresA.isNotEmpty && genresB.isNotEmpty;
    if (!hasGenres) {
      return (albumScore * 0.7 + artistScore * 0.3).clamp(0.0, 1.0);
    }
    return (albumScore * 0.5 + artistScore * 0.25 + genreScore * 0.25)
        .clamp(0.0, 1.0);
  }

  String _normCountry(dynamic c) {
    final v = (c as String?)?.trim().toLowerCase() ?? '';
    return v.isEmpty ? 'казахстан' : v;
  }

  /// Радиус «приграничной» близости: люди из соседней страны попадают в
  /// ленту, если живут не дальше этого расстояния (Актобе ↔ Оренбург ≈ 130 км).
  static const double _kCrossBorderRadiusKm = 300.0;

  /// Подходит ли кандидат по гео: своя страна — всегда; чужая — только если
  /// он близко по координатам. Если координат нет, остаёмся в рамках страны.
  bool _geoEligible(
      String myCountry, GeoPoint? myLoc, Map<String, dynamic> data) {
    final otherCountry = _normCountry(data['country']);
    if (otherCountry == myCountry) return true;

    final otherLoc = data['location'];
    if (myLoc == null || otherLoc is! GeoPoint) return false;

    final d = GeoUtils.distanceKm(
      myLoc.latitude,
      myLoc.longitude,
      otherLoc.latitude,
      otherLoc.longitude,
    );
    return d <= _kCrossBorderRadiusKm;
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

      final mod = ModerationService();
      final hidden = await mod.fetchHiddenUids(currentUserId);
      final shadowed = await mod.fetchShadowBannedUids();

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
        if (shadowed.contains(doc.id)) continue;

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

  /// Сохраняет выбранную рамку аватара (поле `avatarFrame`). 'none' — снять.
  Future<void> updateAvatarFrame(String uid, String frameId) async {
    try {
      await _db.collection(_usersCollection).doc(uid).set(
        {'avatarFrame': frameId},
        SetOptions(merge: true),
      );
      AppLogger.i(_tag, 'updateAvatarFrame: $uid → $frameId');
    } catch (e, st) {
      AppLogger.e(_tag, 'updateAvatarFrame failed', error: e, stackTrace: st);
      rethrow;
    }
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
      // Обновляем поведенческие сигналы SPARK 2.0 (best-effort, не блокирует UI).
      _updateMatchSignals(currentUserId, swipedUserId, isLiked);
    } catch (e, st) {
      AppLogger.e(_tag, 'recordSwipe failed', error: e, stackTrace: st);
    }
  }

  Future<void> _updateMatchSignals(
      String meId, String otherId, bool liked) async {
    try {
      final meRef = _db.collection(_usersCollection).doc(meId);
      final meSnap = await meRef.get();
      if (!meSnap.exists) return;
      final me = UserModel.fromFirestore(meSnap);

      final myUpdates = <String, dynamic>{
        'swipeCount': me.swipeCount + 1,
      };

      // Учимся на лайках: двигаем taste к метрикам того, кого лайкнули.
      if (liked) {
        final otherSnap =
            await _db.collection(_usersCollection).doc(otherId).get();
        if (otherSnap.exists) {
          final other = UserModel.fromFirestore(otherSnap);
          final metrics = {
            'geo': _geoScore(me.location, other.location),
            'age': _ageScore(me.age, other.age),
            'music': _musicScore(me.favoriteAlbums, other.favoriteAlbums),
            'activity': _activityScore(other),
            'verify': other.hasVerificationBadge ? 1.0 : 0.5,
            'complete': _completenessScore(other),
          };
          const tasteAlpha = 0.15;
          final taste = Map<String, double>.from(me.taste);
          metrics.forEach((key, val) {
            final prev = taste[key] ?? 0.5;
            taste[key] = prev * (1 - tasteAlpha) + val * tasteAlpha;
          });
          myUpdates['taste'] = taste;
        }
      }

      await meRef.set(myUpdates, SetOptions(merge: true));
    } catch (e) {
      AppLogger.w(_tag, 'updateMatchSignals failed: $e');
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

        // Взаимный лайк: если получатель уже лайкал отправителя — это матч,
        // уведомляем обоих отдельным баннером.
        try {
          final reverse = await _db
              .collection(_likeRequestsCollection)
              .where('senderId', isEqualTo: receiverId)
              .where('receiverId', isEqualTo: senderId)
              .limit(1)
              .get();
          if (reverse.docs.isNotEmpty) {
            final sender = await getUserProfile(senderId);
            final receiver = await getUserProfile(receiverId);
            final batch = _db.batch();
            batch.set(_db.collection('notifications').doc(), {
              'userId': senderId,
              'kind': 'match',
              'fromUid': receiverId,
              'title': 'Взаимный лайк!',
              'body': 'У вас совпадение с ${receiver?.name ?? 'пользователем'}',
              'read': false,
              'createdAt': FieldValue.serverTimestamp(),
            });
            batch.set(_db.collection('notifications').doc(), {
              'userId': receiverId,
              'kind': 'match',
              'fromUid': senderId,
              'title': 'Взаимный лайк!',
              'body': 'У вас совпадение с ${sender?.name ?? 'пользователем'}',
              'read': false,
              'createdAt': FieldValue.serverTimestamp(),
            });
            await batch.commit();
          }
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

  /// Удалить чат: чистим сообщения (best-effort) и сам документ чата.
  Future<void> deleteChat(String chatId) async {
    try {
      final msgs = await _db
          .collection(_chatsCollection)
          .doc(chatId)
          .collection(_messagesCollection)
          .limit(400)
          .get();
      for (var i = 0; i < msgs.docs.length; i += 400) {
        final end =
            (i + 400 < msgs.docs.length) ? i + 400 : msgs.docs.length;
        final batch = _db.batch();
        for (var j = i; j < end; j++) {
          batch.delete(msgs.docs[j].reference);
        }
        await batch.commit();
      }
      await _db.collection(_chatsCollection).doc(chatId).delete();
    } catch (e, st) {
      AppLogger.e(_tag, 'deleteChat failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Отметить/снять статус «печатает…» в чате.
  Future<void> setTyping(
      String chatId, String uid, bool typing) async {
    try {
      await _db.collection(_chatsCollection).doc(chatId).set({
        'typing': {
          uid: typing ? FieldValue.serverTimestamp() : FieldValue.delete(),
        }
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Поток: печатает ли собеседник [otherUid] прямо сейчас (свежее 5 секунд).
  Stream<bool> watchTyping(String chatId, String otherUid) {
    return _db.collection(_chatsCollection).doc(chatId).snapshots().map((doc) {
      final typing = doc.data()?['typing'];
      if (typing is! Map) return false;
      final ts = typing[otherUid];
      if (ts is! Timestamp) return false;
      return DateTime.now().difference(ts.toDate()).inSeconds < 5;
    });
  }

  /// Скрыть чат только у себя (как «удалить у меня»). У собеседника остаётся.
  Future<void> hideChatForMe(
      {required String myUid, required String chatId}) async {
    await _db
        .collection(_usersCollection)
        .doc(myUid)
        .collection('hiddenChats')
        .doc(chatId)
        .set({'at': FieldValue.serverTimestamp()});
  }

  Stream<Set<String>> watchHiddenChatIds(String myUid) {
    return _db
        .collection(_usersCollection)
        .doc(myUid)
        .collection('hiddenChats')
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
  }

  /// Избранные чаты (закреп) — хранятся у меня: users/{me}/chatFavorites/{chatId}.
  Future<void> setChatFavorite({
    required String myUid,
    required String chatId,
    required bool favorite,
  }) async {
    final ref = _db
        .collection(_usersCollection)
        .doc(myUid)
        .collection('chatFavorites')
        .doc(chatId);
    if (favorite) {
      await ref.set({'at': FieldValue.serverTimestamp()});
    } else {
      await ref.delete();
    }
  }

  Stream<Set<String>> watchFavoriteChatIds(String myUid) {
    return _db
        .collection(_usersCollection)
        .doc(myUid)
        .collection('chatFavorites')
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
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
