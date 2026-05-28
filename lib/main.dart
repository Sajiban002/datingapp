import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/auth_wrapper.dart';
import 'package:dating_app/pages/onboarding_intro_page.dart';
import 'package:dating_app/firebase_options.dart';
import 'package:dating_app/services/in_app_banner_service.dart';
import 'package:dating_app/theme/app_theme.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/theme/theme_reveal_scope.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
  );

  await initializeDateFormatting('ru', null);

  await themeController.load();

  AppTheme.precache();

  runApp(const SparkApp());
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
