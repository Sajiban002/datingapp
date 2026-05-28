import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Per-user "do not disturb" / muted state.
///
/// Stores a tiny doc under `users/{myUid}/mutes/{otherUid}`. Used by the
/// in-app notification banner to skip muted senders, and surfaced in the chat
/// header as a small bell-off icon.
class MuteService {
  MuteService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String myUid) =>
      _db.collection('users').doc(myUid).collection('mutes');

  Future<void> mute({required String myUid, required String otherUid}) async {
    if (myUid == otherUid) return;
    await _col(myUid).doc(otherUid).set({
      'uid': otherUid,
      'since': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unmute({required String myUid, required String otherUid}) async {
    await _col(myUid).doc(otherUid).delete();
  }

  Future<bool> isMuted({required String myUid, required String otherUid}) async {
    if (myUid == otherUid) return false;
    final s = await _col(myUid).doc(otherUid).get();
    return s.exists;
  }

  Stream<bool> watchMuted({
    required String myUid,
    required String otherUid,
  }) {
    if (myUid == otherUid) return Stream.value(false);
    return _col(myUid)
        .doc(otherUid)
        .snapshots()
        .map((s) => s.exists);
  }

  Stream<Set<String>> watchMutedUids(String myUid) {
    return _col(myUid)
        .snapshots()
        .map((q) => q.docs.map((d) => d.id).toSet());
  }
}
