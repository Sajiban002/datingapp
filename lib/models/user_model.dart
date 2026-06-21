import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/album_layout.dart';
import 'package:dating_app/models/subscription.dart';

enum Gender { male, female, other }
enum VerificationStatus { pending, autoPending, approved, rejected, notSubmitted }

extension VerificationStatusExtension on VerificationStatus {
  String get displayName {
    switch (this) {
      case VerificationStatus.pending:
        return 'На рассмотрении';
      case VerificationStatus.autoPending:
        return 'Авто-проверка';
      case VerificationStatus.approved:
        return 'Подтверждён';
      case VerificationStatus.rejected:
        return 'Отклонён';
      case VerificationStatus.notSubmitted:
        return 'Не отправлен';
    }
  }

  String get emoji {
    switch (this) {
      case VerificationStatus.pending:
        return '⏳';
      case VerificationStatus.autoPending:
        return '⚡';
      case VerificationStatus.approved:
        return '✅';
      case VerificationStatus.rejected:
        return '❌';
      case VerificationStatus.notSubmitted:
        return '📄';
    }
  }
}

class UserModel {
  final String uid;
  final String? name;
  final int? age;
  final Gender? gender;
  final String? about;
  final GeoPoint? location;
  final String? city;

  final String? username;

  final String? usernameLower;

  final String? avatarUrl;
  final String? coverImageUrl;
  final List<String>? photoAlbum;

  /// Кастомная обложка «карточки» пользователя — показывается на вкладке
  /// «Карточка» и в ленте свайпа. Если не задана, используется аватар.
  /// PRO/PLUS могут поставить сюда анимированный GIF ([cardIsAnimated] = true).
  final String? cardImageUrl;
  final bool cardIsAnimated;

  /// Ключ рамки аватара-«кружка» (см. [AvatarFrame]). 'none' — без рамки.
  /// PLUS открывает цветные кольца, PRO — анимированные (огонь, сердцебиение…).
  final String avatarFrame;

  /// Раскладка фотоальбома (размеры/порядок плиток для сетки-конструктора).
  /// null/пусто — альбом показывается обычной сеткой 1×1.
  final List<AlbumTile>? albumLayout;

  final List<FavoriteAlbum>? favoriteAlbums;

  final bool isProfileComplete;
  final DateTime? createdAt;
  final DateTime? lastActive;
  final bool isOnline;

  /// Хочет ли пользователь показывать статус «в сети» (приватность).
  final bool showOnline;

  /// Аватар прошёл авто-проверку компьютерным зрением (SafeSearch).
  final bool avatarModerated;

  final bool isVerified;
  final VerificationStatus verificationStatus;
  final DateTime? verificationSubmittedAt;
  final DateTime? verificationReviewedAt;
  final String? verificationNotes;

  final bool? showNearby;
  final bool? showOnMap;

  /// Уровень подписки, как хранится в Firestore ('free'/'plus'/'pro').
  final SubscriptionTier subscriptionTier;

  /// До какого момента действует платная подписка. null — бессрочно/нет.
  final DateTime? subscriptionUntil;

  /// Подписка отменена пользователем: продление отключено, но доступ
  /// сохраняется до [subscriptionUntil].
  final bool subscriptionCancelled;

  /// Привязанная карта (маскированная) — для показа в настройках подписки.
  final PaymentCard? paymentCard;

  // ── Поведенческие сигналы для алгоритма SPARK 2.0 ──
  /// ELO-привлекательность: растёт, когда пользователя лайкают, падает при
  /// пропусках. Используется для двусторонней совместимости. По умолчанию 1000.
  final double desirability;

  /// Сколько свайпов сделал пользователь (для затухания «разведки»).
  final int swipeCount;

  /// Доля лайков среди свайпов 0..1 — насколько пользователь «щедр» на лайки
  /// (его избирательность и вероятность ответить взаимностью).
  final double likeRate;

  /// Выученные предпочтения: средняя величина каждой метрики у тех, кого
  /// пользователь лайкал. Ключи: geo/age/music/activity/verify/complete.
  final Map<String, double> taste;

  UserModel({
    required this.uid,
    this.name,
    this.age,
    this.gender,
    this.about,
    this.location,
    this.city,
    this.username,
    this.usernameLower,
    this.avatarUrl,
    this.coverImageUrl,
    this.photoAlbum,
    this.cardImageUrl,
    this.cardIsAnimated = false,
    this.avatarFrame = 'none',
    this.albumLayout,
    this.favoriteAlbums,
    required this.isProfileComplete,
    this.createdAt,
    this.lastActive,
    this.isOnline = false,
    this.showOnline = true,
    this.avatarModerated = false,
    this.isVerified = false,
    this.verificationStatus = VerificationStatus.notSubmitted,
    this.verificationSubmittedAt,
    this.verificationReviewedAt,
    this.verificationNotes,
    this.showNearby,
    this.showOnMap,
    this.subscriptionTier = SubscriptionTier.free,
    this.subscriptionUntil,
    this.subscriptionCancelled = false,
    this.paymentCard,
    this.desirability = 1000.0,
    this.swipeCount = 0,
    this.likeRate = 0.5,
    this.taste = const {},
  });

  /// Действующий уровень подписки с учётом срока действия.
  /// Если подписка истекла — пользователь снова на [SubscriptionTier.free].
  SubscriptionTier get activeTier {
    if (subscriptionTier == SubscriptionTier.free) {
      return SubscriptionTier.free;
    }
    if (subscriptionUntil != null &&
        subscriptionUntil!.isBefore(DateTime.now())) {
      return SubscriptionTier.free;
    }
    return subscriptionTier;
  }

  /// Права текущего пользователя (учитывают срок подписки).
  Entitlements get entitlements => Entitlements.of(activeTier);

  bool get isPlus => activeTier.atLeast(SubscriptionTier.plus);
  bool get isPro => activeTier == SubscriptionTier.pro;

  /// Будет ли подписка продлеваться (false — если отменена пользователем).
  bool get willRenew => activeTier.isPaid && !subscriptionCancelled;

  /// Честный статус «в сети»: учитывает приватность (showOnline), флаг
  /// присутствия и свежесть последней активности (≤ 2 минут). Если приложение
  /// убили без сброса флага — устаревший lastActive вернёт «офлайн».
  bool get isOnlineNow {
    if (!showOnline) return false;
    if (!isOnline) return false;
    final la = lastActive;
    if (la == null) return false;
    return DateTime.now().difference(la) < const Duration(minutes: 2);
  }

  String get nameAndAge =>
      name != null && age != null ? '$name, $age' : name ?? 'Без имени';

  String? get mainPhoto {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) return avatarUrl;
    if (photoAlbum != null && photoAlbum!.isNotEmpty) return photoAlbum!.first;
    return null;
  }

  /// Есть ли у пользователя своя обложка карточки (отличная от аватара).
  bool get hasCustomCard => cardImageUrl != null && cardImageUrl!.isNotEmpty;

  /// Обложка для «карточки»: кастомная картинка/GIF, иначе — аватар или
  /// первое фото альбома. Используется в ленте свайпа и на вкладке «Карточка».
  String? get cardCover => hasCustomCard ? cardImageUrl : mainPhoto;

  String get verificationStatusEmoji => verificationStatus.emoji;
  String get verificationStatusName => verificationStatus.displayName;

  bool get hasVerificationBadge =>
      isVerified && verificationStatus == VerificationStatus.approved;

  factory UserModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return UserModel(
      uid: snapshot.id,
      name: data['name'],
      age: data['age'],
      gender: data['gender'] != null
          ? Gender.values.firstWhere(
              (e) => e.toString() == 'Gender.${data['gender']}',
              orElse: () => Gender.other,
            )
          : null,
      about: data['about'],
      location: data['location'],
      city: data['city'],
      username: data['username'] as String?,
      usernameLower: data['usernameLower'] as String?,
      avatarUrl: data['avatarUrl'],
      coverImageUrl: data['coverImageUrl'],
      photoAlbum: (data['photoAlbum'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      cardImageUrl: data['cardImageUrl'] as String?,
      cardIsAnimated: data['cardIsAnimated'] == true,
      avatarFrame: (data['avatarFrame'] as String?)?.trim().isNotEmpty == true
          ? data['avatarFrame'] as String
          : 'none',
      albumLayout: data['albumLayout'] is List
          ? AlbumLayout.parse(data['albumLayout'])
          : null,
      favoriteAlbums: (data['favoriteAlbums'] as List<dynamic>?)
          ?.map((e) => FavoriteAlbum.fromMap(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      isProfileComplete: data['isProfileComplete'] ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      lastActive: (data['lastActive'] as Timestamp?)?.toDate(),
      isOnline: data['isOnline'] ?? false,
      showOnline: (data['privacy'] is Map)
          ? (data['privacy']['showOnline'] != false)
          : true,
      avatarModerated: data['avatarModerated'] == true,
      isVerified: data['isVerified'] ?? false,
      verificationStatus: data['verificationStatus'] != null
          ? VerificationStatus.values.firstWhere(
              (e) =>
                  e.toString() ==
                  'VerificationStatus.${data['verificationStatus']}',
              orElse: () => VerificationStatus.notSubmitted,
            )
          : VerificationStatus.notSubmitted,
      verificationSubmittedAt:
          (data['verificationSubmittedAt'] as Timestamp?)?.toDate(),
      verificationReviewedAt:
          (data['verificationReviewedAt'] as Timestamp?)?.toDate(),
      verificationNotes: data['verificationNotes'],
      showNearby: data['showNearby'] as bool?,
      showOnMap: data['showOnMap'] as bool?,
      subscriptionTier:
          SubscriptionTierX.fromRaw(data['subscriptionTier'] as String?),
      subscriptionUntil:
          (data['subscriptionUntil'] as Timestamp?)?.toDate(),
      subscriptionCancelled: data['subscriptionCancelled'] as bool? ?? false,
      paymentCard: data['paymentCard'] is Map
          ? PaymentCard.fromMap(
              Map<String, dynamic>.from(data['paymentCard'] as Map))
          : null,
      desirability: (data['desirability'] as num?)?.toDouble() ?? 1000.0,
      swipeCount: (data['swipeCount'] as num?)?.toInt() ?? 0,
      likeRate: (data['likeRate'] as num?)?.toDouble() ?? 0.5,
      taste: (data['taste'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
          ) ??
          const {},
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      if (name != null) "name": name,
      if (age != null) "age": age,
      if (gender != null) "gender": gender.toString().split('.').last,
      if (about != null) "about": about,
      if (location != null) "location": location,
      if (city != null) "city": city,
      if (username != null) "username": username,
      if (usernameLower != null) "usernameLower": usernameLower,
      if (avatarUrl != null) "avatarUrl": avatarUrl,
      if (coverImageUrl != null) "coverImageUrl": coverImageUrl,
      if (photoAlbum != null) "photoAlbum": photoAlbum,
      if (cardImageUrl != null) "cardImageUrl": cardImageUrl,
      "cardIsAnimated": cardIsAnimated,
      "avatarFrame": avatarFrame,
      if (albumLayout != null)
        "albumLayout": AlbumLayout.serialize(albumLayout!),
      if (favoriteAlbums != null)
        "favoriteAlbums": favoriteAlbums!.map((a) => a.toMap()).toList(),
      "isProfileComplete": isProfileComplete,
      if (createdAt != null) "createdAt": Timestamp.fromDate(createdAt!),
      if (lastActive != null) "lastActive": Timestamp.fromDate(lastActive!),
      "isOnline": isOnline,
      "isVerified": isVerified,
      "verificationStatus": verificationStatus.toString().split('.').last,
      if (verificationSubmittedAt != null)
        "verificationSubmittedAt":
            Timestamp.fromDate(verificationSubmittedAt!),
      if (verificationReviewedAt != null)
        "verificationReviewedAt":
            Timestamp.fromDate(verificationReviewedAt!),
      if (verificationNotes != null) "verificationNotes": verificationNotes,
      if (showNearby != null) "showNearby": showNearby,
      if (showOnMap != null) "showOnMap": showOnMap,
      "subscriptionTier": subscriptionTier.raw,
      if (subscriptionUntil != null)
        "subscriptionUntil": Timestamp.fromDate(subscriptionUntil!),
      "subscriptionCancelled": subscriptionCancelled,
      if (paymentCard != null) "paymentCard": paymentCard!.toMap(),
    };
  }

  UserModel copyWith({
    String? uid,
    String? name,
    int? age,
    Gender? gender,
    String? about,
    GeoPoint? location,
    String? city,
    String? username,
    String? usernameLower,
    String? avatarUrl,
    String? coverImageUrl,
    List<String>? photoAlbum,
    String? cardImageUrl,
    bool? cardIsAnimated,
    String? avatarFrame,
    List<AlbumTile>? albumLayout,
    List<FavoriteAlbum>? favoriteAlbums,
    bool? isProfileComplete,
    DateTime? createdAt,
    DateTime? lastActive,
    bool? isOnline,
    bool? showOnline,
    bool? avatarModerated,
    bool? isVerified,
    VerificationStatus? verificationStatus,
    DateTime? verificationSubmittedAt,
    DateTime? verificationReviewedAt,
    String? verificationNotes,
    bool? showNearby,
    bool? showOnMap,
    SubscriptionTier? subscriptionTier,
    DateTime? subscriptionUntil,
    bool? subscriptionCancelled,
    PaymentCard? paymentCard,
    double? desirability,
    int? swipeCount,
    double? likeRate,
    Map<String, double>? taste,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      about: about ?? this.about,
      location: location ?? this.location,
      city: city ?? this.city,
      username: username ?? this.username,
      usernameLower: usernameLower ?? this.usernameLower,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      photoAlbum: photoAlbum ?? this.photoAlbum,
      cardImageUrl: cardImageUrl ?? this.cardImageUrl,
      cardIsAnimated: cardIsAnimated ?? this.cardIsAnimated,
      avatarFrame: avatarFrame ?? this.avatarFrame,
      albumLayout: albumLayout ?? this.albumLayout,
      favoriteAlbums: favoriteAlbums ?? this.favoriteAlbums,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      createdAt: createdAt ?? this.createdAt,
      lastActive: lastActive ?? this.lastActive,
      isOnline: isOnline ?? this.isOnline,
      showOnline: showOnline ?? this.showOnline,
      avatarModerated: avatarModerated ?? this.avatarModerated,
      isVerified: isVerified ?? this.isVerified,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      verificationSubmittedAt:
          verificationSubmittedAt ?? this.verificationSubmittedAt,
      verificationReviewedAt:
          verificationReviewedAt ?? this.verificationReviewedAt,
      verificationNotes: verificationNotes ?? this.verificationNotes,
      showNearby: showNearby ?? this.showNearby,
      showOnMap: showOnMap ?? this.showOnMap,
      subscriptionTier: subscriptionTier ?? this.subscriptionTier,
      subscriptionUntil: subscriptionUntil ?? this.subscriptionUntil,
      subscriptionCancelled:
          subscriptionCancelled ?? this.subscriptionCancelled,
      paymentCard: paymentCard ?? this.paymentCard,
      desirability: desirability ?? this.desirability,
      swipeCount: swipeCount ?? this.swipeCount,
      likeRate: likeRate ?? this.likeRate,
      taste: taste ?? this.taste,
    );
  }
}

class FavoriteAlbum {
  final String name;
  final String artist;
  final String? imageUrl;
  final String? mbid;
  final String? url;

  /// Жанры/теги из Last.fm (album.getInfo → toptags). Нужны алгоритму, чтобы
  /// подбирать людей со схожим вкусом не только по альбому и автору, но и по
  /// жанру музыки. Хранятся в нижнем регистре.
  final List<String> genres;

  const FavoriteAlbum({
    required this.name,
    required this.artist,
    this.imageUrl,
    this.mbid,
    this.url,
    this.genres = const [],
  });

  String get key => '${artist.toLowerCase()}::${name.toLowerCase()}';

  FavoriteAlbum copyWith({List<String>? genres}) => FavoriteAlbum(
        name: name,
        artist: artist,
        imageUrl: imageUrl,
        mbid: mbid,
        url: url,
        genres: genres ?? this.genres,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'artist': artist,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (mbid != null) 'mbid': mbid,
        if (url != null) 'url': url,
        if (genres.isNotEmpty) 'genres': genres,
      };

  factory FavoriteAlbum.fromMap(Map<String, dynamic> m) => FavoriteAlbum(
        name: (m['name'] ?? '') as String,
        artist: (m['artist'] ?? '') as String,
        imageUrl: m['imageUrl'] as String?,
        mbid: m['mbid'] as String?,
        url: m['url'] as String?,
        genres: (m['genres'] as List<dynamic>?)
                ?.map((e) => e.toString().toLowerCase().trim())
                .where((e) => e.isNotEmpty)
                .toList() ??
            const [],
      );
}

class VerificationRequest {
  final String userId;
  final String? selfieUrl;
  final String? documentUrl;
  final VerificationStatus status;
  final DateTime submittedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? reviewNotes;
  final String? documentType;

  VerificationRequest({
    required this.userId,
    this.selfieUrl,
    this.documentUrl,
    required this.status,
    required this.submittedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewNotes,
    this.documentType,
  });

  factory VerificationRequest.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return VerificationRequest(
      userId: data['userId'] ?? snapshot.id,
      selfieUrl: data['selfieUrl'],
      documentUrl: data['documentUrl'],
      status: data['status'] != null
          ? VerificationStatus.values.firstWhere(
              (e) => e.toString() == 'VerificationStatus.${data['status']}',
              orElse: () => VerificationStatus.pending,
            )
          : VerificationStatus.pending,
      submittedAt: (data['submittedAt'] as Timestamp).toDate(),
      reviewedAt: (data['reviewedAt'] as Timestamp?)?.toDate(),
      reviewedBy: data['reviewedBy'],
      reviewNotes: data['reviewNotes'],
      documentType: data['documentType'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      if (selfieUrl != null) 'selfieUrl': selfieUrl,
      if (documentUrl != null) 'documentUrl': documentUrl,
      'status': status.toString().split('.').last,
      'submittedAt': Timestamp.fromDate(submittedAt),
      if (reviewedAt != null) 'reviewedAt': Timestamp.fromDate(reviewedAt!),
      if (reviewedBy != null) 'reviewedBy': reviewedBy,
      if (reviewNotes != null) 'reviewNotes': reviewNotes,
      if (documentType != null) 'documentType': documentType,
    };
  }
}
