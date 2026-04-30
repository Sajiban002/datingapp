
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/pages/welcome_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  static const String _tag = 'AuthWrapper';

  Future<bool> _isProfileComplete(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      return doc.data()?['isProfileComplete'] == true;
    } catch (e, st) {
      AppLogger.e(_tag, 'status check failed', error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const WelcomePage();
        }

        final user = authSnapshot.data!;

        return FutureBuilder<bool>(
          future: _isProfileComplete(user.uid),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const _LoadingScreen();
            }
            final complete = snap.data ?? false;
            if (!complete) return const ProfileSetupPage();
            return const MainNavigationPage();
          },
        );
      },
    );
  }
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
