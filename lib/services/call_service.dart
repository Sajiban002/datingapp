
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/call_model.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

class CallService {
  CallService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  static const _tag = 'CallService';
  static const _col = 'calls';

  final FirebaseFirestore _db;

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  String? _currentCallId;
  bool _isCaller = false;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _callSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _candSub;

  final StreamController<CallModel> _callUpdates =
      StreamController.broadcast();
  Stream<CallModel> get callUpdates => _callUpdates.stream;

  MediaStream? get remoteStream => _remoteStream;

  static const Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
        ],
      },
    ],
    'sdpSemantics': 'unified-plan',
  };

  Stream<List<CallModel>> watchIncoming(String myUid) {
    return _db
        .collection(_col)
        .where('calleeId', isEqualTo: myUid)
        .where('status', isEqualTo: 'ringing')
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => CallModel.fromFirestore(d)).toList())
        .handleError((e, _) {
      AppLogger.w(_tag, 'watchIncoming error: $e');
    });
  }

  Stream<CallModel> watchCall(String callId) {
    return _db
        .collection(_col)
        .doc(callId)
        .snapshots()
        .map((d) => CallModel.fromFirestore(d));
  }

  Future<String> startCall({
    required String callerId,
    required String callerName,
    required String callerAvatar,
    required String calleeId,
    required String calleeName,
    required String calleeAvatar,
  }) async {
    final callId = const Uuid().v4();
    _currentCallId = callId;
    _isCaller = true;

    await _ensurePeerConnection(callId: callId, asCaller: true);
    await _addLocalAudio();

    final offer = await _pc!.createOffer({'offerToReceiveAudio': 1});
    await _pc!.setLocalDescription(offer);

    await _db.collection(_col).doc(callId).set({
      'callerId': callerId,
      'callerName': callerName,
      'callerAvatar': callerAvatar,
      'calleeId': calleeId,
      'calleeName': calleeName,
      'calleeAvatar': calleeAvatar,
      'status': 'ringing',
      'offer': {'sdp': offer.sdp, 'type': offer.type},
      'createdAt': FieldValue.serverTimestamp(),
    });

    _listenForAnswer(callId);
    _listenForRemoteCandidates(callId, remoteCollection: 'calleeCandidates');
    _listenForCallDoc(callId);

    AppLogger.i(_tag, 'startCall $callId');
    return callId;
  }

  Future<void> acceptCall(String callId) async {
    _currentCallId = callId;
    _isCaller = false;

    final doc = await _db.collection(_col).doc(callId).get();
    final data = doc.data();
    if (data == null) throw StateError('Звонок не найден');
    final offer = data['offer'] as Map?;
    if (offer == null) throw StateError('Нет offer');

    await _ensurePeerConnection(callId: callId, asCaller: false);
    await _addLocalAudio();

    await _pc!.setRemoteDescription(
      RTCSessionDescription(offer['sdp'] as String, offer['type'] as String),
    );
    final answer = await _pc!.createAnswer({'offerToReceiveAudio': 1});
    await _pc!.setLocalDescription(answer);

    await _db.collection(_col).doc(callId).update({
      'answer': {'sdp': answer.sdp, 'type': answer.type},
      'status': 'active',
      'answeredAt': FieldValue.serverTimestamp(),
    });

    _listenForRemoteCandidates(callId, remoteCollection: 'callerCandidates');
    _listenForCallDoc(callId);
    AppLogger.i(_tag, 'acceptCall $callId');
  }

  Future<void> declineCall(String callId) async {
    try {
      await _db.collection(_col).doc(callId).update({
        'status': 'declined',
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'declineCall failed', error: e, stackTrace: st);
    }
  }

  Future<void> hangUp() async {
    final id = _currentCallId;
    try {
      if (id != null) {
        final snap = await _db.collection(_col).doc(id).get();
        final d = snap.data();
        String status = 'ended';
        if (d != null && d['status'] == 'ringing' && _isCaller) {
          status = 'missed';
        }
        await _db.collection(_col).doc(id).update({
          'status': status,
          'endedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e, st) {
      AppLogger.e(_tag, 'hangUp update failed', error: e, stackTrace: st);
    } finally {
      await _teardown();
    }
  }

  bool setMuted(bool mute) {
    final tracks = _localStream?.getAudioTracks() ?? [];
    for (final t in tracks) {
      t.enabled = !mute;
    }
    return mute;
  }

  Future<void> setSpeakerphone(bool on) async {
    try {
      await Helper.setSpeakerphoneOn(on);
    } catch (e) {
      AppLogger.w(_tag, 'setSpeakerphone failed: $e');
    }
  }

  Future<void> dispose() async {
    await _teardown();
    await _callUpdates.close();
  }

  Future<void> _ensurePeerConnection({
    required String callId,
    required bool asCaller,
  }) async {
    _pc = await createPeerConnection(_rtcConfig);

    _pc!.onIceCandidate = (candidate) async {
      if (candidate.candidate == null) return;
      final col = asCaller ? 'callerCandidates' : 'calleeCandidates';
      await _db
          .collection(_col)
          .doc(callId)
          .collection(col)
          .add(candidate.toMap());
    };

    _pc!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
      }
    };

    _pc!.onConnectionState = (state) {
      AppLogger.i(_tag, 'peer state: $state');
    };
  }

  Future<void> _addLocalAudio() async {
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
    for (final t in _localStream!.getTracks()) {
      await _pc!.addTrack(t, _localStream!);
    }
  }

  void _listenForAnswer(String callId) {
    _callSub = _db.collection(_col).doc(callId).snapshots().listen((snap) async {
      final data = snap.data();
      if (data == null || _pc == null) return;
      final answer = data['answer'] as Map?;
      if (answer != null &&
          (await _pc!.getRemoteDescription()) == null) {
        await _pc!.setRemoteDescription(
          RTCSessionDescription(
            answer['sdp'] as String,
            answer['type'] as String,
          ),
        );
      }
    });
  }

  void _listenForRemoteCandidates(
    String callId, {
    required String remoteCollection,
  }) {
    _candSub?.cancel();
    _candSub = _db
        .collection(_col)
        .doc(callId)
        .collection(remoteCollection)
        .snapshots()
        .listen((snap) async {
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final d = change.doc.data();
          if (d == null) continue;
          final cand = RTCIceCandidate(
            d['candidate'] as String?,
            d['sdpMid'] as String?,
            (d['sdpMLineIndex'] as num?)?.toInt(),
          );
          try {
            await _pc?.addCandidate(cand);
          } catch (e) {
            AppLogger.w(_tag, 'addCandidate failed: $e');
          }
        }
      }
    });
  }

  void _listenForCallDoc(String callId) {
    _db.collection(_col).doc(callId).snapshots().listen((snap) async {
      final model = CallModel.fromFirestore(snap);
      _callUpdates.add(model);
      if (model.isOver) {
        await _teardown();
      }
    });
  }

  Future<void> _teardown() async {
    try {
      await _callSub?.cancel();
      await _candSub?.cancel();
      _callSub = null;
      _candSub = null;
      final tracks = _localStream?.getTracks() ?? [];
      for (final t in tracks) {
        await t.stop();
      }
      await _localStream?.dispose();
      _localStream = null;
      _remoteStream = null;
      await _pc?.close();
      _pc = null;
      _currentCallId = null;
      _isCaller = false;
    } catch (e) {
      AppLogger.w(_tag, 'teardown error: $e');
    }
  }
}
