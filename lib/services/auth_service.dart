import 'package:firebase_auth/firebase_auth.dart';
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
    // Сначала гасим таймер и стираем нашу копию токена,
    // затем Firebase инвалидирует сам ID Token.
    TokenService.instance.stop();
    await _auth.signOut();
  }

  Stream<User?> get user => _auth.authStateChanges();
}
