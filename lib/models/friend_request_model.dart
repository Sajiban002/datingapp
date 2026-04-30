
import 'package:cloud_firestore/cloud_firestore.dart';

enum FriendRequestStatus { pending, accepted, declined, cancelled }

extension FriendRequestStatusX on FriendRequestStatus {
  String get raw => toString().split('.').last;

  static FriendRequestStatus fromRaw(String? s) {
    switch (s) {
      case 'accepted':
        return FriendRequestStatus.accepted;
      case 'declined':
        return FriendRequestStatus.declined;
      case 'cancelled':
        return FriendRequestStatus.cancelled;
      case 'pending':
      default:
        return FriendRequestStatus.pending;
    }
  }
}

class FriendRequest {
  final String id;
  final String fromUid;
  final String toUid;
  final FriendRequestStatus status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  final String? fromName;
  final String? fromUsername;
  final String? fromAvatarUrl;

  const FriendRequest({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.status,
    required this.createdAt,
    this.respondedAt,
    this.fromName,
    this.fromUsername,
    this.fromAvatarUrl,
  });

  static String idFor({required String fromUid, required String toUid}) =>
      '${fromUid}_$toUid';

  factory FriendRequest.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> snap) {
    final d = snap.data() ?? const <String, dynamic>{};
    return FriendRequest(
      id: snap.id,
      fromUid: d['fromUid'] as String? ?? '',
      toUid: d['toUid'] as String? ?? '',
      status: FriendRequestStatusX.fromRaw(d['status'] as String?),
      createdAt:
          (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      respondedAt: (d['respondedAt'] as Timestamp?)?.toDate(),
      fromName: d['fromName'] as String?,
      fromUsername: d['fromUsername'] as String?,
      fromAvatarUrl: d['fromAvatarUrl'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'fromUid': fromUid,
        'toUid': toUid,
        'participants': [fromUid, toUid],
        'status': status.raw,
        'createdAt': Timestamp.fromDate(createdAt),
        if (respondedAt != null)
          'respondedAt': Timestamp.fromDate(respondedAt!),
        if (fromName != null) 'fromName': fromName,
        if (fromUsername != null) 'fromUsername': fromUsername,
        if (fromAvatarUrl != null) 'fromAvatarUrl': fromAvatarUrl,
      };
}

enum FriendshipState {
  none,
  outgoingPending,
  incomingPending,
  friends,
  self,
}
