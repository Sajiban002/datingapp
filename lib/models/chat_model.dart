
import 'package:cloud_firestore/cloud_firestore.dart';

class ChatModel {
  final String id;
  final List<String> participants;
  final String lastMessage;
  final Timestamp lastMessageTimestamp;
  final Map<String, int> unreadCount;
  final Map<String, dynamic>? participantsData;

  ChatModel({
    required this.id,
    required this.participants,
    required this.lastMessage,
    required this.lastMessageTimestamp,
    required this.unreadCount,
    this.participantsData,
  });

  factory ChatModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return ChatModel(
      id: snapshot.id,
      participants: List<String>.from(data['participants'] ?? []),
      lastMessage: data['lastMessage'] ?? '',
      lastMessageTimestamp: data['lastMessageTimestamp'] ?? Timestamp.now(),
      unreadCount: Map<String, int>.from(data['unreadCount'] ?? {}),
      participantsData: data['participantsData'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'participants': participants,
      'lastMessage': lastMessage,
      'lastMessageTimestamp': lastMessageTimestamp,
      'unreadCount': unreadCount,
      if (participantsData != null) 'participantsData': participantsData,
    };
  }

  String getOtherUserId(String currentUserId) {
    return participants.firstWhere(
      (id) => id != currentUserId,
      orElse: () => '',
    );
  }

  int getUnreadCount(String userId) {
    return unreadCount[userId] ?? 0;
  }
}

class MessageModel {
  final String id;
  final String senderId;
  final String text;
  final Timestamp timestamp;
  final bool isRead;
  final String? imageUrl;

  final String? voiceUrl;

  final int? voiceDurationMs;

  final String? stickerUrl;

  final String? videoNoteUrl;

  final int? videoNoteDurationMs;

  final String? videoNoteThumbUrl;

  final bool deleted;

  MessageModel({
    required this.id,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.isRead = false,
    this.imageUrl,
    this.voiceUrl,
    this.voiceDurationMs,
    this.stickerUrl,
    this.videoNoteUrl,
    this.videoNoteDurationMs,
    this.videoNoteThumbUrl,
    this.deleted = false,
  });

  MessageModel copyWithText(String newText) => MessageModel(
        id: id,
        senderId: senderId,
        text: newText,
        timestamp: timestamp,
        isRead: isRead,
        imageUrl: imageUrl,
        voiceUrl: voiceUrl,
        voiceDurationMs: voiceDurationMs,
        stickerUrl: stickerUrl,
        videoNoteUrl: videoNoteUrl,
        videoNoteDurationMs: videoNoteDurationMs,
        videoNoteThumbUrl: videoNoteThumbUrl,
        deleted: deleted,
      );

  bool get isVoice =>
      !deleted && voiceUrl != null && voiceUrl!.isNotEmpty;
  bool get isSticker =>
      !deleted && stickerUrl != null && stickerUrl!.isNotEmpty;
  bool get isVideoNote =>
      !deleted && videoNoteUrl != null && videoNoteUrl!.isNotEmpty;
  bool get isImage =>
      !deleted && imageUrl != null && imageUrl!.isNotEmpty;

  factory MessageModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? {};
    return MessageModel(
      id: snapshot.id,
      senderId: data['senderId'] ?? '',
      text: data['text'] ?? '',
      timestamp: data['timestamp'] ?? Timestamp.now(),
      isRead: data['isRead'] ?? false,
      imageUrl: data['imageUrl'] as String?,
      voiceUrl: data['voiceUrl'] as String?,
      voiceDurationMs: (data['voiceDurationMs'] as num?)?.toInt(),
      stickerUrl: data['stickerUrl'] as String?,
      videoNoteUrl: data['videoNoteUrl'] as String?,
      videoNoteDurationMs:
          (data['videoNoteDurationMs'] as num?)?.toInt(),
      videoNoteThumbUrl: data['videoNoteThumbUrl'] as String?,
      deleted: data['deleted'] == true,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'senderId': senderId,
      'text': text,
      'timestamp': timestamp,
      'isRead': isRead,
      if (imageUrl != null) 'imageUrl': imageUrl,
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