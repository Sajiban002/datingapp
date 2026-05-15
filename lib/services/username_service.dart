
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/utils/app_logger.dart';

class UsernameValidationError implements Exception {
  final String message;
  UsernameValidationError(this.message);
  @override
  String toString() => message;
}

class UsernameService {
  static const String _tag = 'UsernameService';
  static const String _registry = 'usernames';
  static const String _users = 'users';

  final FirebaseFirestore _db;
  UsernameService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  static const int minLength = 3;
  static const int maxLength = 20;
  static final RegExp _allowed = RegExp(r'^[a-zA-Z0-9._]+$');

  static String normalize(String raw) {
    var s = raw.trim();
    if (s.startsWith('@')) s = s.substring(1);
    return s;
  }

  static void validateFormat(String raw) {
    final s = normalize(raw);
    if (s.isEmpty) {
      throw UsernameValidationError('Введите ник');
    }
    if (s.length < minLength) {
      throw UsernameValidationError('Минимум $minLength символа');
    }
    if (s.length > maxLength) {
      throw UsernameValidationError('Максимум $maxLength символов');
    }
    if (!_allowed.hasMatch(s)) {
      throw UsernameValidationError(
          'Только латиница, цифры, точка и подчёркивание');
    }
    if (s.startsWith('.') || s.startsWith('_')) {
      throw UsernameValidationError('Не может начинаться с . или _');
    }
    if (s.endsWith('.') || s.endsWith('_')) {
      throw UsernameValidationError('Не может заканчиваться на . или _');
    }
    if (s.contains('..')) {
      throw UsernameValidationError('Двух точек подряд быть не может');
    }
  }

  Future<bool> isAvailable(String username, {required String uid}) async {
    validateFormat(username);
    final lower = normalize(username).toLowerCase();
    final snap = await _db.collection(_registry).doc(lower).get();
    if (!snap.exists) return true;
    final ownerUid = (snap.data() ?? const {})['uid'] as String?;
    return ownerUid == uid;
  }

  Future<void> claim({
    required String uid,
    required String username,
  }) async {
    validateFormat(username);
    final canonical = normalize(username);
    final lower = canonical.toLowerCase();

    final userRef = _db.collection(_users).doc(uid);
    final newRef = _db.collection(_registry).doc(lower);

    try {
      await _db.runTransaction((tx) async {
        final userSnap = await tx.get(userRef);
        final newSnap = await tx.get(newRef);

        if (newSnap.exists) {
          final ownerUid = (newSnap.data() ?? const {})['uid'] as String?;
          if (ownerUid != uid) {
            throw UsernameValidationError('Этот ник уже занят');
          }
        }

        final oldLower =
            (userSnap.data() ?? const {})['usernameLower'] as String?;
        if (oldLower != null && oldLower.isNotEmpty && oldLower != lower) {
          final oldRef = _db.collection(_registry).doc(oldLower);
          tx.delete(oldRef);
        }

        tx.set(newRef, {
          'uid': uid,
          'takenAt': FieldValue.serverTimestamp(),
        });

        tx.update(userRef, {
          'username': canonical,
          'usernameLower': lower,
        });
      });
    } on UsernameValidationError {
      rethrow;
    } catch (e, st) {
      AppLogger.e(_tag, 'claim($username) failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<List<UserModel>> searchByUsername(
    String prefix, {
    int limit = 20,
    Set<String>? excludeUids,
  }) async {
    final p = normalize(prefix).toLowerCase();
    if (p.isEmpty) return const [];

    final all = await _db.collection(_users).limit(300).get();
    AppLogger.i(_tag, 'searchByUsername("$p") scan ${all.docs.length}');

    final list = <UserModel>[];
    for (final d in all.docs) {
      final data = d.data();
      final name = ((data['name'] as String?) ?? '').toLowerCase();
      final username = ((data['username'] as String?) ?? '').toLowerCase();
      final ulow = ((data['usernameLower'] as String?) ?? '').toLowerCase();
      final hits =
          name.contains(p) || username.contains(p) || ulow.contains(p);
      if (!hits) continue;
      if (excludeUids != null && excludeUids.contains(d.id)) continue;
      list.add(UserModel.fromFirestore(d));
    }

    if (list.isEmpty) {
      try {
        final exact = await findByExactUsername(p);
        if (exact != null &&
            !(excludeUids?.contains(exact.uid) ?? false)) {
          list.add(exact);
        }
      } catch (_) {}
    }

    list.sort((a, b) {
      final aUl = (a.usernameLower ?? a.username ?? a.name ?? '').toLowerCase();
      final bUl = (b.usernameLower ?? b.username ?? b.name ?? '').toLowerCase();
      final aStarts = aUl.startsWith(p) ? 0 : 1;
      final bStarts = bUl.startsWith(p) ? 0 : 1;
      if (aStarts != bStarts) return aStarts.compareTo(bStarts);
      return aUl.compareTo(bUl);
    });

    AppLogger.i(_tag, 'searchByUsername("$p") matched ${list.length}');
    if (list.length > limit) return list.sublist(0, limit);
    return list;
  }

  Future<UserModel?> findByExactUsername(String username) async {
    final lower = normalize(username).toLowerCase();
    if (lower.isEmpty) return null;
    final regSnap = await _db.collection(_registry).doc(lower).get();
    if (!regSnap.exists) return null;
    final ownerUid = (regSnap.data() ?? const {})['uid'] as String?;
    if (ownerUid == null) return null;
    final userSnap = await _db.collection(_users).doc(ownerUid).get();
    if (!userSnap.exists) return null;
    return UserModel.fromFirestore(userSnap);
  }
}
