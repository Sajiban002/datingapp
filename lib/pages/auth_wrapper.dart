import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/admin/admin_shell.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/pages/welcome_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        final user = authSnapshot.data;
        if (user == null) {
          return const WelcomePage();
        }

        
        
        
        return _AuthGate(
          key: ValueKey('auth_gate_${user.uid}'),
          uid: user.uid,
        );
      },
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate({super.key, required this.uid});
  final String uid;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  /// Кэшируем проверку администратора один раз на жизнь виджета — иначе
  /// FutureBuilder перезапускал бы её (чтение/удаление в Firestore) на каждом
  /// ребилде (смена темы, поворот экрана и т.п.) и вызывал мерцание при входе.
  late final Future<bool> _adminFuture = _resolveAndCleanAdmin();

  /// Admin accounts have no presence in the normal app: the legacy `users/{uid}`
  /// document (if any) is wiped on every admin login so they never appear in
  /// the swipe feed, search, or chat lists. There's no toggle — admin = admin.
  Future<bool> _resolveAndCleanAdmin() async {
    final uid = widget.uid;
    final db = FirebaseFirestore.instance;
    final adminDoc = await db.collection('admins').doc(uid).get();
    final isAdmin = adminDoc.exists;
    if (isAdmin) {
      try {
        final userDoc = await db.collection('users').doc(uid).get();
        if (userDoc.exists) {
          await db.collection('users').doc(uid).delete();
        }
      } catch (_) {
        // Best-effort: even if cleanup fails we still route to AdminShell.
      }
    }
    return isAdmin;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _adminFuture,
      builder: (context, adminSnap) {
        if (adminSnap.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        final isAdmin = adminSnap.data == true;
        if (isAdmin) return const AdminShell();

        return _UserGate(uid: widget.uid);
      },
    );
  }
}

class _UserGate extends StatefulWidget {
  const _UserGate({required this.uid});
  final String uid;

  @override
  State<_UserGate> createState() => _UserGateState();
}

class _UserGateState extends State<_UserGate> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream =
      FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .snapshots();

  /// Как только профиль подтверждён завершённым, мы больше никогда не
  /// возвращаем экран настройки из-за случайного «пустого» кадра снапшота —
  /// именно из-за него экран «Настройка профиля» мелькал при входе.
  bool _sawComplete = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return _ErrorRetry(
            message: 'Не удалось проверить профиль.',
            onRetry: () => FirebaseAuth.instance.signOut(),
          );
        }

        final doc = snap.data;
        // Снапшота ещё нет — ждём, не показывая ничего «лишнего».
        if (doc == null) return const _LoadingScreen();

        final data = doc.exists
            ? (doc.data() ?? const <String, dynamic>{})
            : const <String, dynamic>{};

        // Бан проверяем только по реально существующему документу.
        if (doc.exists) {
          final ts = data['bannedUntil'];
          DateTime? bannedUntil;
          if (ts is Timestamp) bannedUntil = ts.toDate();
          if (bannedUntil != null && bannedUntil.isAfter(DateTime.now())) {
            return _BannedScreen(
              until: bannedUntil,
              reason: data['banReason'] as String?,
            );
          }
        }

        final complete = doc.exists && data['isProfileComplete'] == true;
        if (complete) {
          _sawComplete = true;
          return const MainNavigationPage();
        }

        // Уже были в приложении в этой сессии — не выкидываем на настройку
        // из-за промежуточного «пустого» снапшота.
        if (_sawComplete) return const MainNavigationPage();

        // Первый снапшот ещё «оседает» — показываем загрузку, а не форму.
        // Это и убирает мелькание экрана настройки при входе.
        if (snap.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        // Подтверждённое состояние: пользователь авторизован, но профиль
        // действительно не заполнен (новый аккаунт) — ведём на настройку.
        return const ProfileSetupPage();
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: scheme.primary),
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded,
                  size: 56, color: scheme.onSurface.withOpacity(0.5)),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: onRetry,
                child: const Text('Войти заново'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannedScreen extends StatelessWidget {
  const _BannedScreen({required this.until, this.reason});
  final DateTime until;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final left = until.difference(DateTime.now());
    final hours = left.inHours;
    final minutes = left.inMinutes % 60;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.block_rounded, size: 72, color: scheme.error),
              const SizedBox(height: 18),
              Text(
                'Извините, ваш аккаунт\nвременно заблокирован',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Ещё $hours ч. $minutes мин.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: scheme.onSurface.withOpacity(0.7),
                ),
              ),
              if (reason != null && reason!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Причина: $reason',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: scheme.error),
                ),
              ],
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Выйти из аккаунта'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
