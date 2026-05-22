import 'package:cloud_firestore/cloud_firestore.dart';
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

        return _AuthGate(uid: user.uid);
      },
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate({required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const _LoadingScreen();
        }

        if (snap.hasError) {
          return _ErrorRetry(
            message: 'Не удалось проверить профиль.',
            onRetry: () => FirebaseAuth.instance.signOut(),
          );
        }

        final data = snap.data?.data() ?? const <String, dynamic>{};

        final ts = data['bannedUntil'];
        DateTime? bannedUntil;
        if (ts is Timestamp) bannedUntil = ts.toDate();
        final isBanned =
            bannedUntil != null && bannedUntil.isAfter(DateTime.now());
        if (isBanned) {
          return _BannedScreen(
            until: bannedUntil!,
            reason: data['banReason'] as String?,
          );
        }

        final complete = data['isProfileComplete'] == true;
        if (!complete) return const ProfileSetupPage();

        return const MainNavigationPage();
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
                'Аккаунт заблокирован',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                reason ?? 'Поступило слишком много жалоб от пользователей.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withOpacity(0.65),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Осталось: ${hours}ч ${minutes}м',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                },
                child: const Text('Выйти'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
