// lib/pages/auth_wrapper.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/welcome_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/verification_pending_page.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  /// Проверяет статус профиля и верификации пользователя
  Future<Map<String, dynamic>> _checkUserStatus(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      
      if (!doc.exists) {
        return {
          'isProfileComplete': false,
          'verificationStatus': 'notSubmitted',
        };
      }
      
      final data = doc.data();
      if (data == null) {
        return {
          'isProfileComplete': false,
          'verificationStatus': 'notSubmitted',
        };
      }
      
      return {
        'isProfileComplete': data['isProfileComplete'] ?? false,
        'verificationStatus': data['verificationStatus'] ?? 'notSubmitted',
      };
    } catch (e) {
      print("Ошибка при проверке статуса пользователя: $e");
      return {
        'isProfileComplete': false,
        'verificationStatus': 'notSubmitted',
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
        
        // Если НЕ авторизован - показываем WelcomePage
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const WelcomePage();
        }
        
        final user = authSnapshot.data!;
        
        // Проверяем статус профиля и верификации
        return FutureBuilder<Map<String, dynamic>>(
          future: _checkUserStatus(user.uid),
          builder: (context, statusSnapshot) {
            
            if (statusSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }
            
            final status = statusSnapshot.data ?? {
              'isProfileComplete': false,
              'verificationStatus': 'notSubmitted',
            };
            
            final isProfileComplete = status['isProfileComplete'] as bool;
            final verificationStatus = status['verificationStatus'] as String;
            
            // ЛОГИКА НАВИГАЦИИ:
            
            // 1. Если профиль не завершен - идем на настройку профиля
            if (!isProfileComplete) {
              return const ProfileSetupPage();
            }
            
            // 2. Если профиль завершен, но верификация на рассмотрении - экран ожидания
            if (verificationStatus == 'pending') {
              return const VerificationPendingPage();
            }
            
            if (verificationStatus == 'approved' || verificationStatus == 'notSubmitted') {
              return const MainNavigationPage();
            }
            
            if (verificationStatus == 'rejected') {
              return const VerificationPendingPage();
            }
            
            // Fallback - в приложение
            return const MainNavigationPage();
          },
        );
      },
    );
  }
}