import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/utils/app_logger.dart';

class RoomService {
  RoomService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  static const String _tag = 'RoomService';
  static const String _col = 'rooms';

  final FirebaseFirestore _db;

  // ── Пароли приватных комнат ───────────────────────────────────────────
  // Пароль в открытом виде не хранится: держим случайную соль и SHA-256
  // хэш от «соль:пароль». Проверка идёт сравнением хэшей.

  static String _hashPassword(String salt, String password) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();

  static String _generateSalt([int len = 16]) {
    final r = Random.secure();
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(len, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Верный ли пароль для приватной комнаты. Для открытой — всегда true.
  static bool verifyRoomPassword(RoomModel room, String password) {
    if (!room.isPrivate) return true;
    final salt = room.passwordSalt;
    final hash = room.passwordHash;
    // Приватная комната без сохранённого пароля не блокирует вход.
    if (salt == null || hash == null) return true;
    return _hashPassword(salt, password.trim()) == hash;
  }

  Stream<List<RoomModel>> watchRooms({
    bool verifiedOnlyFilter = false,
    String? categoryId,
  }) {
    Query<Map<String, dynamic>> q = _db.collection(_col);
    if (verifiedOnlyFilter) {
      q = q.where('verifiedOnly', isEqualTo: true);
    }
    if (categoryId != null && categoryId.isNotEmpty) {
      q = q.where('category', isEqualTo: categoryId);
    }
    q = q.orderBy('lastMessageAt', descending: true).limit(100);

    return q
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => RoomModel.fromFirestore(d)).toList())
        .handleError((e, st) {
      AppLogger.w(_tag, 'watchRooms error: $e');
    }, test: _isPermissionError);
  }

  Stream<RoomModel> watchRoom(String roomId) {
    return _db
        .collection(_col)
        .doc(roomId)
        .snapshots()
        .map((d) => RoomModel.fromFirestore(d))
        .handleError((e, st) {
      AppLogger.w(_tag, 'watchRoom error: $e');
    }, test: _isPermissionError);
  }

  Future<String> createRoom({
    required String title,
    required String category,
    String? description,
    required String createdBy,
    required String createdByName,
    required bool createdByVerified,
    required int maxParticipants,
    required RoomGenderFilter genderFilter,
    required bool verifiedOnly,
    RoomJoinMode joinMode = RoomJoinMode.open,
    bool isPrivate = false,
    String? password,
  }) async {
    try {
      // Для приватной комнаты с паролем считаем соль+хэш заранее.
      String? salt;
      String? hash;
      final pw = password?.trim() ?? '';
      if (isPrivate && pw.isNotEmpty) {
        salt = _generateSalt();
        hash = _hashPassword(salt, pw);
      }
      final doc = await _db.collection(_col).add({
        'title': title.trim(),
        'category': category,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'createdBy': createdBy,
        'createdByName': createdByName,
        'createdByVerified': createdByVerified,
        'maxParticipants': maxParticipants,
        'genderFilter': genderFilter.name,
        'verifiedOnly': verifiedOnly,
        'participants': [createdBy],
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': 'Комната создана',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'theme': 'default',
        'joinMode': joinMode.name,
        'pendingRequests': const <String>[],
        'isPrivate': isPrivate,
        if (salt != null) 'passwordSalt': salt,
        if (hash != null) 'passwordHash': hash,
      });
      await _sendSystemMessage(
        doc.id,
        '$createdByName создал(а) комнату',
      );
      AppLogger.i(_tag, 'createRoom ${doc.id}');
      return doc.id;
    } catch (e, st) {
      AppLogger.e(_tag, 'createRoom failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<JoinResult> join(RoomModel room, {
    required String userId,
    required String userName,
    String? password,
  }) async {
    if (room.participants.contains(userId)) return JoinResult.alreadyIn;
    // Приватная комната: сначала пароль, потом обычная логика входа.
    if (room.isPrivate && !verifyRoomPassword(room, password ?? '')) {
      return JoinResult.wrongPassword;
    }
    try {
      if (room.joinMode == RoomJoinMode.approval) {
        if (room.pendingRequests.contains(userId)) {
          return JoinResult.pending;
        }
        await _db.collection(_col).doc(room.id).update({
          'pendingRequests': FieldValue.arrayUnion([userId]),
        });
        return JoinResult.pending;
      }

      // Атомарная проверка вместимости: читаем свежий список участников
      // в транзакции — иначе при гонке можно было зайти в полную комнату
      // (баг 7/7). Если мест нет — бросаем ошибку.
      final ref = _db.collection(_col).doc(room.id);
      await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? const <String, dynamic>{};
        final participants =
            List<String>.from(data['participants'] ?? const []);
        final maxP = (data['maxParticipants'] as num?)?.toInt() ??
            room.maxParticipants;
        if (participants.contains(userId)) return; // уже внутри
        if (participants.length >= maxP) {
          throw StateError('Комната заполнена');
        }
        tx.update(ref, {
          'participants': FieldValue.arrayUnion([userId]),
        });
      });
      await _sendSystemMessage(room.id, '$userName присоединился(ась)');
      return JoinResult.joined;
    } catch (e, st) {
      AppLogger.e(_tag, 'join failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> approveJoinRequest({
    required String roomId,
    required String userId,
    required String userName,
  }) async {
    try {
      await _db.collection(_col).doc(roomId).update({
        'pendingRequests': FieldValue.arrayRemove([userId]),
        'participants': FieldValue.arrayUnion([userId]),
      });
      await _sendSystemMessage(roomId, '$userName присоединился(ась)');
    } catch (e, st) {
      AppLogger.e(_tag, 'approveJoinRequest failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> rejectJoinRequest({
    required String roomId,
    required String userId,
  }) async {
    try {
      await _db.collection(_col).doc(roomId).update({
        'pendingRequests': FieldValue.arrayRemove([userId]),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'rejectJoinRequest failed',
          error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> kickMember({
    required String roomId,
    required String userId,
    required String userName,
  }) async {
    try {
      await _db.collection(_col).doc(roomId).update({
        'participants': FieldValue.arrayRemove([userId]),
      });
      await _sendSystemMessage(roomId, '$userName удалён(а) из комнаты');
    } catch (e, st) {
      AppLogger.e(_tag, 'kickMember failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<bool> leave(String roomId, {
    required String userId,
    required String userName,
  }) async {
    try {
      final roomRef = _db.collection(_col).doc(roomId);
      final snap = await roomRef.get();
      if (!snap.exists) return false;
      final data = snap.data()!;
      final isCreator = data['createdBy'] == userId;

      if (isCreator) {
        await deleteRoom(roomId);
        return true;
      }

      await roomRef.update({
        'participants': FieldValue.arrayRemove([userId]),
      });
      await _sendSystemMessage(roomId, '$userName вышел(ла)');
      return false;
    } catch (e, st) {
      AppLogger.e(_tag, 'leave failed', error: e, stackTrace: st);
      return false;
    }
  }

  Future<void> closeRoom(String roomId, {required String userId}) async {
    try {
      final roomRef = _db.collection(_col).doc(roomId);
      final snap = await roomRef.get();
      if (!snap.exists) return;
      if (snap.data()?['createdBy'] != userId) {
        throw Exception('Закрыть комнату может только создатель');
      }
      await roomRef.update({'closed': true});
      await _sendSystemMessage(roomId, 'Комната закрыта для новых участников');
    } catch (e, st) {
      AppLogger.e(_tag, 'closeRoom failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> reopenRoom(String roomId, {required String userId}) async {
    try {
      final roomRef = _db.collection(_col).doc(roomId);
      final snap = await roomRef.get();
      if (!snap.exists) return;
      if (snap.data()?['createdBy'] != userId) {
        throw Exception('Открыть комнату может только создатель');
      }
      await roomRef.update({'closed': false});
      await _sendSystemMessage(roomId, 'Комната снова открыта для всех');
    } catch (e, st) {
      AppLogger.e(_tag, 'reopenRoom failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Создатель ставит/меняет пароль: комната становится приватной.
  Future<void> setRoomPassword({
    required String roomId,
    required String userId,
    required String password,
  }) async {
    final pw = password.trim();
    if (pw.length < 4) {
      throw Exception('Пароль слишком короткий (минимум 4 символа)');
    }
    final roomRef = _db.collection(_col).doc(roomId);
    final snap = await roomRef.get();
    if (!snap.exists) return;
    if (snap.data()?['createdBy'] != userId) {
      throw Exception('Менять пароль может только создатель');
    }
    final salt = _generateSalt();
    final hash = _hashPassword(salt, pw);
    final wasPrivate = snap.data()?['isPrivate'] == true;
    await roomRef.update({
      'isPrivate': true,
      'passwordSalt': salt,
      'passwordHash': hash,
    });
    await _sendSystemMessage(
      roomId,
      wasPrivate ? 'Пароль комнаты изменён' : 'Комната стала приватной',
    );
  }

  /// Создатель убирает пароль: комната снова открытая.
  Future<void> removeRoomPassword({
    required String roomId,
    required String userId,
  }) async {
    final roomRef = _db.collection(_col).doc(roomId);
    final snap = await roomRef.get();
    if (!snap.exists) return;
    if (snap.data()?['createdBy'] != userId) {
      throw Exception('Менять пароль может только создатель');
    }
    await roomRef.update({
      'isPrivate': false,
      'passwordSalt': FieldValue.delete(),
      'passwordHash': FieldValue.delete(),
    });
    await _sendSystemMessage(roomId, 'Комната снова открытая');
  }

  Future<void> changeTheme({
    required String roomId,
    required String themeId,
    required String themeLabel,
    required String userName,
  }) async {
    try {
      await _db.collection(_col).doc(roomId).update({
        'theme': themeId,
      });
      await _sendSystemMessage(
        roomId,
        '$userName поменял(а) тему на «$themeLabel»',
      );
      AppLogger.i(_tag, 'changeTheme $roomId -> $themeId');
    } catch (e, st) {
      AppLogger.e(_tag, 'changeTheme failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> deleteRoom(String roomId) async {
    try {
      final msgs = await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .get();
      final batch = _db.batch();
      for (final m in msgs.docs) {
        batch.delete(m.reference);
      }
      batch.delete(_db.collection(_col).doc(roomId));
      await batch.commit();
    } catch (e, st) {
      AppLogger.e(_tag, 'deleteRoom failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Stream<List<RoomMessage>> watchMessages(String roomId) {
    return _db
        .collection(_col)
        .doc(roomId)
        .collection('messages')
        .orderBy('sentAt', descending: false)
        .limit(200)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => RoomMessage.fromFirestore(d))
            .toList())
        .handleError((e, st) {
      AppLogger.w(_tag, 'watchMessages error: $e');
    }, test: _isPermissionError);
  }

  static bool _isPermissionError(dynamic e) {
    final s = e.toString().toLowerCase();
    return s.contains('permission-denied') ||
        s.contains('insufficient permissions');
  }

  Future<void> sendImageMessage({
    required String roomId,
    required String authorId,
    required String authorName,
    required bool authorVerified,
    required String imageUrl,
  }) async {
    try {
      final now = DateTime.now();
      await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .add({
        'authorId': authorId,
        'authorName': authorName,
        'authorVerified': authorVerified,
        'text': '',
        'imageUrl': imageUrl,
        'sentAt': Timestamp.fromDate(now),
        'isSystem': false,
      });
      await _db.collection(_col).doc(roomId).update({
        'lastMessage': '📷 Фото',
        'lastMessageAt': Timestamp.fromDate(now),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendImageMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> deleteMessage({
    required String roomId,
    required String messageId,
    required String currentUserId,
  }) async {
    try {
      final roomRef = _db.collection(_col).doc(roomId);
      final msgRef = roomRef.collection('messages').doc(messageId);

      final roomSnap = await roomRef.get();
      final msgSnap = await msgRef.get();
      if (!roomSnap.exists || !msgSnap.exists) return;

      final isCreator =
          roomSnap.data()?['createdBy'] == currentUserId;
      final isAuthor =
          msgSnap.data()?['authorId'] == currentUserId;

      if (!isCreator && !isAuthor) {
        throw Exception('Удалить может только автор или создатель комнаты');
      }

      await msgRef.update({
        'deleted': true,
        'text': '',
        'voiceUrl': null,
        'stickerUrl': null,
        'videoNoteUrl': null,
        'imageUrl': null,
        'deletedAt': FieldValue.serverTimestamp(),
        'deletedBy': currentUserId,
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'deleteMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> _ensureParticipant(String roomId, String userId) async {
    final roomSnap = await _db.collection(_col).doc(roomId).get();
    if (!roomSnap.exists) {
      throw StateError('Комната не существует');
    }
    final participants =
        List<String>.from(roomSnap.data()?['participants'] ?? const []);
    if (!participants.contains(userId)) {
      throw StateError('Вы больше не участник этой комнаты');
    }
  }

  Future<void> sendMessage({
    required String roomId,
    required String authorId,
    required String authorName,
    required bool authorVerified,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    try {
      await _ensureParticipant(roomId, authorId);
      final now = DateTime.now();
      await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .add({
        'authorId': authorId,
        'authorName': authorName,
        'authorVerified': authorVerified,
        'text': trimmed,
        'sentAt': Timestamp.fromDate(now),
        'isSystem': false,
      });
      await _db.collection(_col).doc(roomId).update({
        'lastMessage': trimmed,
        'lastMessageAt': Timestamp.fromDate(now),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendSticker({
    required String roomId,
    required String authorId,
    required String authorName,
    required bool authorVerified,
    required String stickerUrl,
  }) async {
    try {
      final now = DateTime.now();
      await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .add({
        'authorId': authorId,
        'authorName': authorName,
        'authorVerified': authorVerified,
        'text': '',
        'stickerUrl': stickerUrl,
        'sentAt': Timestamp.fromDate(now),
        'isSystem': false,
      });
      await _db.collection(_col).doc(roomId).update({
        'lastMessage': 'Стикер',
        'lastMessageAt': Timestamp.fromDate(now),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendSticker failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendVoiceMessage({
    required String roomId,
    required String authorId,
    required String authorName,
    required bool authorVerified,
    required String voiceUrl,
    required int durationMs,
  }) async {
    try {
      final now = DateTime.now();
      await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .add({
        'authorId': authorId,
        'authorName': authorName,
        'authorVerified': authorVerified,
        'text': '',
        'voiceUrl': voiceUrl,
        'voiceDurationMs': durationMs,
        'sentAt': Timestamp.fromDate(now),
        'isSystem': false,
      });
      await _db.collection(_col).doc(roomId).update({
        'lastMessage': '🎤 Голосовое сообщение',
        'lastMessageAt': Timestamp.fromDate(now),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendVoiceMessage failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> sendVideoNote({
    required String roomId,
    required String authorId,
    required String authorName,
    required bool authorVerified,
    required String videoUrl,
    required int durationMs,
    String? thumbUrl,
  }) async {
    try {
      final now = DateTime.now();
      await _db
          .collection(_col)
          .doc(roomId)
          .collection('messages')
          .add({
        'authorId': authorId,
        'authorName': authorName,
        'authorVerified': authorVerified,
        'text': '',
        'videoNoteUrl': videoUrl,
        'videoNoteDurationMs': durationMs,
        if (thumbUrl != null) 'videoNoteThumbUrl': thumbUrl,
        'sentAt': Timestamp.fromDate(now),
        'isSystem': false,
      });
      await _db.collection(_col).doc(roomId).update({
        'lastMessage': '🎥 Видео-кружок',
        'lastMessageAt': Timestamp.fromDate(now),
      });
    } catch (e, st) {
      AppLogger.e(_tag, 'sendVideoNote failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> _sendSystemMessage(String roomId, String text) async {
    final now = DateTime.now();
    await _db
        .collection(_col)
        .doc(roomId)
        .collection('messages')
        .add({
      'authorId': 'system',
      'authorName': 'system',
      'authorVerified': false,
      'text': text,
      'sentAt': Timestamp.fromDate(now),
      'isSystem': true,
    });
    await _db.collection(_col).doc(roomId).update({
      'lastMessage': text,
      'lastMessageAt': Timestamp.fromDate(now),
    });
  }
}

enum JoinResult {
  alreadyIn,

  joined,

  pending,

  wrongPassword,
}