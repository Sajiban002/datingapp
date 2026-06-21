import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dating_app/services/presence_service.dart';
import 'package:dating_app/services/token_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<UserCredential?> signUpWithEmailAndPassword(
      String email, String password) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
      // Запускаем авто-рефреш JWT сразу после регистрации.
      await TokenService.instance.start();
      return cred;
    } on FirebaseAuthException {
      return null;
    }
  }

  Future<UserCredential?> signInWithEmailAndPassword(
      String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
          email: email, password: password);
      // Запускаем авто-рефреш JWT сразу после входа.
      await TokenService.instance.start();
      return cred;
    } on FirebaseAuthException {
      return null;
    }
  }

  Future<void> signOut() async {
    // Порядок важен: всё, что требует авторизации, пишем ДО _auth.signOut().
    // После него uid уже null и запись бы не прошла.

    // Сразу выключаем трансляцию геолокации, чтобы после выхода
    // пользователь не оставался виден на карте.
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set({'showOnMap': false, 'mapLastActiveAt': null},
                SetOptions(merge: true))
            .timeout(const Duration(seconds: 3), onTimeout: () {});
      } catch (_) {}
    }

    await PresenceService.instance.stop();
    // Гасим таймер и стираем нашу копию токена,
    // затем Firebase инвалидирует сам ID Token.
    TokenService.instance.stop();
    await _auth.signOut();
  }

  Stream<User?> get user => _auth.authStateChanges();
}
