import 'package:cloud_firestore/cloud_firestore.dart';

enum Gender { male, female, other }
enum MoodStatus { happy, sad, angry, flirty, excited }
enum VerificationStatus { pending, approved, rejected, notSubmitted }

extension MoodStatusExtension on MoodStatus {
  String get emoji {
    switch (this) {
      case MoodStatus.happy:
        return '😊';
      case MoodStatus.sad:
        return '😢';
      case MoodStatus.angry:
        return '😠';
      case MoodStatus.flirty:
        return '😏';
      case MoodStatus.excited:
        return '🤩';
      default:
        return '😊';
    }
  }

  String get name {
    switch (this) {
      case MoodStatus.happy:
        return 'Счастлив';
      case MoodStatus.sad:
        return 'Грустно';
      case MoodStatus.angry:
        return 'Сердит';
      case MoodStatus.flirty:
        return 'Флиртую';
      case MoodStatus.excited:
        return 'Взволнован';
    }
  }
}

extension VerificationStatusExtension on VerificationStatus {
  String get displayName {
    switch (this) {
      case VerificationStatus.pending:
        return 'На рассмотрении';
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

  final String? avatarUrl;
  final String? coverImageUrl;
  final List<String>? photoAlbum;

  final MoodStatus? currentMood;
  final String? moodMessage;

  final bool isProfileComplete;
  final DateTime? createdAt;
  final DateTime? lastActive;
  final bool isOnline;
  
  // Поля верификации
  final bool isVerified;
  final VerificationStatus verificationStatus;
  final DateTime? verificationSubmittedAt;
  final DateTime? verificationReviewedAt;
  final String? verificationNotes;

  UserModel({
    required this.uid,
    this.name,
    this.age,
    this.gender,
    this.about,
    this.location,
    this.city,
    this.avatarUrl,
    this.coverImageUrl,
    this.photoAlbum,
    this.currentMood,
    this.moodMessage,
    required this.isProfileComplete,
    this.createdAt,
    this.lastActive,
    this.isOnline = false,
    this.isVerified = false,
    this.verificationStatus = VerificationStatus.notSubmitted,
    this.verificationSubmittedAt,
    this.verificationReviewedAt,
    this.verificationNotes,
  });

  String get nameAndAge => name != null && age != null ? '$name, $age' : name ?? 'Без имени';

  String? get mainPhoto {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) return avatarUrl;
    if (photoAlbum != null && photoAlbum!.isNotEmpty) return photoAlbum!.first;
    return null;
  }

  String get moodEmoji => currentMood?.emoji ?? '😊';
  String get moodName => currentMood?.name ?? '';
  
  String get verificationStatusEmoji => verificationStatus.emoji;
  String get verificationStatusName => verificationStatus.displayName;
  
  bool get hasVerificationBadge => isVerified && verificationStatus == VerificationStatus.approved;

  factory UserModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> snapshot) {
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
      avatarUrl: data['avatarUrl'],
      coverImageUrl: data['coverImageUrl'],
      photoAlbum: (data['photoAlbum'] as List<dynamic>?)?.map((e) => e.toString()).toList(),
      currentMood: data['currentMood'] != null
          ? MoodStatus.values.firstWhere(
              (e) => e.toString() == 'MoodStatus.${data['currentMood']}',
              orElse: () => MoodStatus.happy,
            )
          : null,
      moodMessage: data['moodMessage'],
      isProfileComplete: data['isProfileComplete'] ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      lastActive: (data['lastActive'] as Timestamp?)?.toDate(),
      isOnline: data['isOnline'] ?? false,
      isVerified: data['isVerified'] ?? false,
      verificationStatus: data['verificationStatus'] != null
          ? VerificationStatus.values.firstWhere(
              (e) => e.toString() == 'VerificationStatus.${data['verificationStatus']}',
              orElse: () => VerificationStatus.notSubmitted,
            )
          : VerificationStatus.notSubmitted,
      verificationSubmittedAt: (data['verificationSubmittedAt'] as Timestamp?)?.toDate(),
      verificationReviewedAt: (data['verificationReviewedAt'] as Timestamp?)?.toDate(),
      verificationNotes: data['verificationNotes'],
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
      if (avatarUrl != null) "avatarUrl": avatarUrl,
      if (coverImageUrl != null) "coverImageUrl": coverImageUrl,
      if (photoAlbum != null) "photoAlbum": photoAlbum,
      if (currentMood != null) "currentMood": currentMood.toString().split('.').last,
      if (moodMessage != null) "moodMessage": moodMessage,
      "isProfileComplete": isProfileComplete,
      if (createdAt != null) "createdAt": Timestamp.fromDate(createdAt!),
      if (lastActive != null) "lastActive": Timestamp.fromDate(lastActive!),
      "isOnline": isOnline,
      "isVerified": isVerified,
      "verificationStatus": verificationStatus.toString().split('.').last,
      if (verificationSubmittedAt != null) "verificationSubmittedAt": Timestamp.fromDate(verificationSubmittedAt!),
      if (verificationReviewedAt != null) "verificationReviewedAt": Timestamp.fromDate(verificationReviewedAt!),
      if (verificationNotes != null) "verificationNotes": verificationNotes,
    };
  }
  
  /// Создает копию объекта с измененными полями
  UserModel copyWith({
    String? uid,
    String? name,
    int? age,
    Gender? gender,
    String? about,
    GeoPoint? location,
    String? city,
    String? avatarUrl,
    String? coverImageUrl,
    List<String>? photoAlbum,
    MoodStatus? currentMood,
    String? moodMessage,
    bool? isProfileComplete,
    DateTime? createdAt,
    DateTime? lastActive,
    bool? isOnline,
    bool? isVerified,
    VerificationStatus? verificationStatus,
    DateTime? verificationSubmittedAt,
    DateTime? verificationReviewedAt,
    String? verificationNotes,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      about: about ?? this.about,
      location: location ?? this.location,
      city: city ?? this.city,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      photoAlbum: photoAlbum ?? this.photoAlbum,
      currentMood: currentMood ?? this.currentMood,
      moodMessage: moodMessage ?? this.moodMessage,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      createdAt: createdAt ?? this.createdAt,
      lastActive: lastActive ?? this.lastActive,
      isOnline: isOnline ?? this.isOnline,
      isVerified: isVerified ?? this.isVerified,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      verificationSubmittedAt: verificationSubmittedAt ?? this.verificationSubmittedAt,
      verificationReviewedAt: verificationReviewedAt ?? this.verificationReviewedAt,
      verificationNotes: verificationNotes ?? this.verificationNotes,
    );
  }
}

/// Модель запроса на верификацию
/// Для будущей системы верификации с админ-панелью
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

  factory VerificationRequest.fromFirestore(DocumentSnapshot<Map<String, dynamic>> snapshot) {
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