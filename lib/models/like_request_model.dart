// lib/models/like_request_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class LikeRequestModel {
  final String id;
  final String senderId;
  final String receiverId;
  final Timestamp timestamp;

  // Дополнительные поля для удобного отображения в UI
  final String senderName;
  final String senderAvatarUrl;

  LikeRequestModel({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.timestamp,
    required this.senderName,
    required this.senderAvatarUrl,
  });

  factory LikeRequestModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    Map<String, dynamic> senderData,
  ) {
    final data = snapshot.data() ?? {};
    return LikeRequestModel(
      id: snapshot.id,
      senderId: data['senderId'] ?? '',
      receiverId: data['receiverId'] ?? '',
      timestamp: data['timestamp'] ?? Timestamp.now(),
      senderName: senderData['name'] ?? 'Неизвестный',
      senderAvatarUrl: senderData['avatarUrl'] ?? '',
    );
  }
}