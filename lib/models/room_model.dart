
import 'package:cloud_firestore/cloud_firestore.dart';

enum RoomGenderFilter { any, female, male }

enum RoomJoinMode { open, approval }

RoomJoinMode _parseJoinMode(String? raw) {
  switch (raw) {
    case 'approval':
      return RoomJoinMode.approval;
    default:
      return RoomJoinMode.open;
  }
}

String joinModeLabel(RoomJoinMode m) {
  switch (m) {
    case RoomJoinMode.open:
      return 'Свободное посещение';
    case RoomJoinMode.approval:
      return 'По согласию создателя';
  }
}

RoomGenderFilter _parseGender(String? raw) {
  switch (raw) {
    case 'female':
      return RoomGenderFilter.female;
    case 'male':
      return RoomGenderFilter.male;
    default:
      return RoomGenderFilter.any;
  }
}

String genderFilterLabel(RoomGenderFilter g) {
  switch (g) {
    case RoomGenderFilter.female:
      return 'Только девушки';
    case RoomGenderFilter.male:
      return 'Только парни';
    case RoomGenderFilter.any:
      return 'Все';
  }
}

class RoomModel {
  final String id;
  final String title;
  final String category;
  final String? description;
  final String createdBy;
  final String createdByName;
  final bool createdByVerified;
  final int maxParticipants;
  final RoomGenderFilter genderFilter;
  final bool verifiedOnly;
  final List<String> participants;
  final DateTime createdAt;
  final String lastMessage;
  final DateTime lastMessageAt;
  final String theme;

  final RoomJoinMode joinMode;

  final List<String> pendingRequests;


  final bool isClosed;

  /// Приватная комната: вход только по паролю. Открытая (false) — вход свободный.
  final bool isPrivate;

  /// Соль и SHA-256 хэш пароля. Пароль в открытом виде нигде не хранится.
  final String? passwordSalt;
  final String? passwordHash;

  RoomModel({
    required this.id,
    required this.title,
    required this.category,
    this.description,
    required this.createdBy,
    required this.createdByName,
    this.createdByVerified = false,
    this.maxParticipants = 8,
    this.genderFilter = RoomGenderFilter.any,
    this.verifiedOnly = false,
    this.participants = const [],
    required this.createdAt,
    this.lastMessage = '',
    required this.lastMessageAt,
    this.theme = 'default',
    this.joinMode = RoomJoinMode.open,
    this.pendingRequests = const [],
    this.isClosed = false,
    this.isPrivate = false,
    this.passwordSalt,
    this.passwordHash,
  });

  int get occupancy => participants.length;
  bool get isFull => participants.length >= maxParticipants;

  factory RoomModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return RoomModel(
      id: snapshot.id,
      title: (data['title'] ?? '') as String,
      category: (data['category'] ?? 'other') as String,
      description: data['description'] as String?,
      createdBy: (data['createdBy'] ?? '') as String,
      createdByName: (data['createdByName'] ?? '') as String,
      createdByVerified: data['createdByVerified'] == true,
      maxParticipants: (data['maxParticipants'] ?? 8) as int,
      genderFilter: _parseGender(data['genderFilter'] as String?),
      verifiedOnly: data['verifiedOnly'] == true,
      participants: List<String>.from(data['participants'] ?? []),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ??
          DateTime.now(),
      lastMessage: (data['lastMessage'] ?? '') as String,
      lastMessageAt: (data['lastMessageAt'] as Timestamp?)?.toDate() ??
          DateTime.now(),
      theme: (data['theme'] ?? 'default') as String,
      joinMode: _parseJoinMode(data['joinMode'] as String?),
      pendingRequests:
          List<String>.from(data['pendingRequests'] ?? const []),
      isClosed: data['closed'] == true,
      isPrivate: data['isPrivate'] == true,
      passwordSalt: data['passwordSalt'] as String?,
      passwordHash: data['passwordHash'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'category': category,
      if (description != null) 'description': description,
      'createdBy': createdBy,
      'createdByName': createdByName,
      'createdByVerified': createdByVerified,
      'maxParticipants': maxParticipants,
      'genderFilter': genderFilter.name,
      'verifiedOnly': verifiedOnly,
      'participants': participants,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastMessage': lastMessage,
      'lastMessageAt': Timestamp.fromDate(lastMessageAt),
      'theme': theme,
      'joinMode': joinMode.name,
      'pendingRequests': pendingRequests,
      'closed': isClosed,
      'isPrivate': isPrivate,
      if (passwordSalt != null) 'passwordSalt': passwordSalt,
      if (passwordHash != null) 'passwordHash': passwordHash,
    };
  }
}

class RoomMessage {
  final String id;
  final String authorId;
  final String authorName;
  final bool authorVerified;
  final String text;
  final DateTime sentAt;
  final bool isSystem;

  final String? voiceUrl;

  final int? voiceDurationMs;

  final String? stickerUrl;

  final String? videoNoteUrl;
  final int? videoNoteDurationMs;
  final String? videoNoteThumbUrl;

  final String? imageUrl;

  final bool deleted;

  RoomMessage({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorVerified = false,
    required this.text,
    required this.sentAt,
    this.isSystem = false,
    this.voiceUrl,
    this.voiceDurationMs,
    this.stickerUrl,
    this.videoNoteUrl,
    this.videoNoteDurationMs,
    this.videoNoteThumbUrl,
    this.imageUrl,
    this.deleted = false,
  });

  bool get isVoice =>
      !deleted && voiceUrl != null && voiceUrl!.isNotEmpty;
  bool get isSticker =>
      !deleted && stickerUrl != null && stickerUrl!.isNotEmpty;
  bool get isVideoNote =>
      !deleted && videoNoteUrl != null && videoNoteUrl!.isNotEmpty;
  bool get isImage =>
      !deleted && imageUrl != null && imageUrl!.isNotEmpty;

  factory RoomMessage.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return RoomMessage(
      id: snapshot.id,
      authorId: (data['authorId'] ?? '') as String,
      authorName: (data['authorName'] ?? '') as String,
      authorVerified: data['authorVerified'] == true,
      text: (data['text'] ?? '') as String,
      sentAt: (data['sentAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isSystem: data['isSystem'] == true,
      voiceUrl: data['voiceUrl'] as String?,
      voiceDurationMs: (data['voiceDurationMs'] as num?)?.toInt(),
      stickerUrl: data['stickerUrl'] as String?,
      videoNoteUrl: data['videoNoteUrl'] as String?,
      videoNoteDurationMs:
          (data['videoNoteDurationMs'] as num?)?.toInt(),
      videoNoteThumbUrl: data['videoNoteThumbUrl'] as String?,
      imageUrl: data['imageUrl'] as String?,
      deleted: data['deleted'] == true,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'authorId': authorId,
      'authorName': authorName,
      'authorVerified': authorVerified,
      'text': text,
      'sentAt': Timestamp.fromDate(sentAt),
      'isSystem': isSystem,
      if (voiceUrl != null) 'voiceUrl': voiceUrl,
      if (voiceDurationMs != null) 'voiceDurationMs': voiceDurationMs,
      if (stickerUrl != null) 'stickerUrl': stickerUrl,
      if (videoNoteUrl != null) 'videoNoteUrl': videoNoteUrl,
      if (videoNoteDurationMs != null)
        'videoNoteDurationMs': videoNoteDurationMs,
      if (videoNoteThumbUrl != null)
        'videoNoteThumbUrl': videoNoteThumbUrl,
    };
  }
}

class RoomCategory {
  final String id;
  final String label;
  final String emoji;
  const RoomCategory(this.id, this.label, this.emoji);
}

const List<RoomCategory> roomCategories = [
  RoomCategory('uno', 'UNO', '🃏'),
  RoomCategory('bunker', 'Бункер', '🛡️'),
  RoomCategory('movies', 'Кино', '🎬'),
  RoomCategory('talk', 'Просто поболтать', '💬'),
  RoomCategory('music', 'Музыка', '🎧'),
  RoomCategory('games', 'Другие игры', '🎮'),
  RoomCategory('other', 'Другое', '✨'),
];

RoomCategory roomCategoryById(String id) {
  return roomCategories.firstWhere(
    (c) => c.id == id,
    orElse: () => roomCategories.last,
  );
}
