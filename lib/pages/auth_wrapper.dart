
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/pages/welcome_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  static const String _tag = 'AuthWrapper';

  // Кешируем Future между ребилдами, иначе любой родительский setState
  // (например, переключение темы) перезапускает _check() и роняет UI на
  // лоадер на доли секунды — отсюда «мигает после логина».
  Future<_GateResult>? _gateFuture;
  String? _gateForUid;

  Future<_GateResult> _check(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final data = doc.data() ?? const {};
      final ts = data['bannedUntil'];
      DateTime? bannedUntil;
      if (ts is Timestamp) bannedUntil = ts.toDate();
      final isBanned =
          bannedUntil != null && bannedUntil.isAfter(DateTime.now());
      return _GateResult(
        isBanned: isBanned,
        bannedUntil: bannedUntil,
        banReason: data['banReason'] as String?,
        complete: data['isProfileComplete'] == true,
      );
    } catch (e, st) {
      AppLogger.e(_tag, 'gate check failed', error: e, stackTrace: st);
      return const _GateResult(
        isBanned: false,
        bannedUntil: null,
        banReason: null,
        complete: false,
      );
    }
  }

  Future<_GateResult> _gateFor(String uid) {
    if (_gateFuture == null || _gateForUid != uid) {
      _gateForUid = uid;
      _gateFuture = _check(uid);
    }
    return _gateFuture!;
  }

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
          // Разлогинились — сбрасываем закешированный gate, иначе при
          // повторном входе под другим (или тем же) аккаунтом мы покажем
          // старые данные и потенциально не пустим пользователя дальше.
          _gateFuture = null;
          _gateForUid = null;
          return const WelcomePage();
        }

        return FutureBuilder<_GateResult>(
          future: _gateFor(user.uid),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const _LoadingScreen();
            }
            final r = snap.data ??
                const _GateResult(
                  isBanned: false,
                  bannedUntil: null,
                  banReason: null,
                  complete: false,
                );

            if (r.isBanned) {
              return _BannedScreen(
                until: r.bannedUntil!,
                reason: r.banReason,
              );
            }
            if (!r.complete) return const ProfileSetupPage();
            return const MainNavigationPage();
          },
        );
      },
    );
  }
}

class _GateResult {
  const _GateResult({
    required this.isBanned,
    required this.bannedUntil,
    required this.banReason,
    required this.complete,
  });
  final bool isBanned;
  final DateTime? bannedUntil;
  final String? banReason;
  final bool complete;
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: AppColors.brand),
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
              Icon(Icons.block_rounded,
                  size: 72, color: AppColors.error),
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
