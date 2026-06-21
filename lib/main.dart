import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/auth_wrapper.dart';
import 'package:dating_app/pages/onboarding_intro_page.dart';
import 'package:dating_app/firebase_options.dart';
import 'package:dating_app/services/dnd_service.dart';
import 'package:dating_app/services/in_app_banner_service.dart';
import 'package:dating_app/services/notification_settings_service.dart';
import 'package:dating_app/services/presence_service.dart';
import 'package:dating_app/services/token_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dating_app/theme/app_theme.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/theme/theme_reveal_scope.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  // Глобально гасим неперехваченные ошибки Firestore вида
  // «INTERNAL ASSERTION FAILED: Unexpected state (ID: ca9 / b815)».
  // Это известный баг JS SDK 12.x, который выскакивает при гонке
  // нескольких listener-ов. Перехват не даёт приложению вылетать
  // и не засоряет UX красным экраном.
  FlutterError.onError = (FlutterErrorDetails details) {
    final msg = details.exceptionAsString();
    if (msg.contains('INTERNAL ASSERTION FAILED') ||
        msg.contains('cloud_firestore/permission-denied')) {
      if (kDebugMode) {
        debugPrint('Suppressed Firestore noise: ${msg.split("\n").first}');
      }
      return;
    }
    FlutterError.presentError(details);
  };

  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    // Единая точка управления авто-рефрешем JWT: таймер живёт ровно столько,
    // сколько есть авторизованный пользователь. На входе/cold-start —
    // запускается, на выходе — гасится (страховка к AuthService.signOut).
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        if (!TokenService.instance.isRunning) {
          TokenService.instance.start();
        }
        PresenceService.instance.start();
      } else {
        TokenService.instance.stop();
        PresenceService.instance.stop();
      }
    });

    await initializeDateFormatting('ru', null);
    await themeController.load();
    await DndService.instance.load();
    await NotificationSettingsService.instance.load();
    AppTheme.precache();

    runApp(const SparkApp());
  }, (error, stack) {
    final msg = error.toString();
    if (msg.contains('INTERNAL ASSERTION FAILED') ||
        msg.contains('cloud_firestore/permission-denied')) {
      if (kDebugMode) {
        debugPrint('Suppressed async Firestore noise: ${msg.split("\n").first}');
      }
      return;
    }
    if (kDebugMode) {
      debugPrint('Unhandled zone error: $error');
    }
  });
}

class SparkApp extends StatelessWidget {
  const SparkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Spark',
          debugShowCheckedModeBanner: false,
          navigatorKey: InAppBanner.navigatorKey,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeController.mode,
          builder: (context, child) {
            return ThemeRevealScope(
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const _AppRoot(),
        );
      },
    );
  }
}

class _AppRoot extends StatefulWidget {
  const _AppRoot();

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  late final Future<bool> _onboardingSeenFuture = OnboardingIntroPage.hasSeen();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _onboardingSeenFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final seen = snapshot.data ?? false;
        if (!seen) return const OnboardingIntroPage();
        return const AuthWrapper();
      },
    );
  }
}
