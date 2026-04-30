
import 'package:cloud_firestore/cloud_firestore.dart';

enum CallStatus {
  ringing,
  active,
  ended,
  declined,
  missed,
  unknown,
}

CallStatus _parseStatus(String? raw) {
  switch (raw) {
    case 'ringing':
      return CallStatus.ringing;
    case 'active':
      return CallStatus.active;
    case 'ended':
      return CallStatus.ended;
    case 'declined':
      return CallStatus.declined;
    case 'missed':
      return CallStatus.missed;
    default:
      return CallStatus.unknown;
  }
}

String callStatusName(CallStatus s) => s.name;

class CallModel {
  final String id;
  final String callerId;
  final String callerName;
  final String callerAvatar;
  final String calleeId;
  final String calleeName;
  final String calleeAvatar;
  final CallStatus status;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;
  final DateTime createdAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;

  CallModel({
    required this.id,
    required this.callerId,
    required this.callerName,
    required this.callerAvatar,
    required this.calleeId,
    required this.calleeName,
    required this.calleeAvatar,
    required this.status,
    this.offer,
    this.answer,
    required this.createdAt,
    this.answeredAt,
    this.endedAt,
  });

  factory CallModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data() ?? {};
    return CallModel(
      id: snap.id,
      callerId: d['callerId'] ?? '',
      callerName: d['callerName'] ?? '',
      callerAvatar: d['callerAvatar'] ?? '',
      calleeId: d['calleeId'] ?? '',
      calleeName: d['calleeName'] ?? '',
      calleeAvatar: d['calleeAvatar'] ?? '',
      status: _parseStatus(d['status']),
      offer: (d['offer'] as Map?)?.cast<String, dynamic>(),
      answer: (d['answer'] as Map?)?.cast<String, dynamic>(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      answeredAt: (d['answeredAt'] as Timestamp?)?.toDate(),
      endedAt: (d['endedAt'] as Timestamp?)?.toDate(),
    );
  }

  bool get isRinging => status == CallStatus.ringing;
  bool get isActive => status == CallStatus.active;
  bool get isOver =>
      status == CallStatus.ended ||
      status == CallStatus.declined ||
      status == CallStatus.missed;
}
