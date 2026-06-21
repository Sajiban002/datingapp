
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/resubmit_verification_page.dart';
import 'package:dating_app/services/verification_service.dart';

class VerificationPendingPage extends StatefulWidget {
  const VerificationPendingPage({super.key});

  @override
  State<VerificationPendingPage> createState() => _VerificationPendingPageState();
}

class _VerificationPendingPageState extends State<VerificationPendingPage> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _pulseAnimation;
  bool _hasShownRejectionDialog = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _statusSub;
  Timer? _autoClaimTimer;
  final _verificationService = VerificationService();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _listenToVerificationStatus();
    // Каждые 30 секунд проверяем, пора ли «закрыть» авто-заявку.
    // Это исправляет зависание заявки в статусе autoPending,
    // когда никто не дёргал claimAutoApproval после истечения 10 минут.
    _autoClaimTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _tryClaimAuto();
    });
    // Один раз сразу при открытии страницы.
    Future.microtask(_tryClaimAuto);
  }

  Future<void> _tryClaimAuto() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await _verificationService.claimAutoApproval(uid);
  }

  @override
  void dispose() {
    _autoClaimTimer?.cancel();
    _statusSub?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  void _listenToVerificationStatus() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _statusSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      if (!snapshot.exists || !mounted) return;
      
      final data = snapshot.data();
      final verificationStatus = data?['verificationStatus'] ?? 'notSubmitted';
      
      if (verificationStatus == 'approved') {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const MainNavigationPage()),
          (route) => false,
        );
      } else if (verificationStatus == 'rejected' && !_hasShownRejectionDialog) {
        _hasShownRejectionDialog = true;
        final rejectionReason = data?['verificationNotes'] ?? 'Документы не прошли проверку.';
        
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            _showRejectionDialog(rejectionReason);
          }
        });
      }
    }, onError: (e) {
    });
  }
  
  void _showRejectionDialog(String reason) {
    if (!mounted) return;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => WillPopScope(
        onWillPop: () async => false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: AppColors.warning, size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Верификация отклонена',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppColors.warning.withOpacity(0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Причина отклонения:',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reason,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Вы можете подать документы повторно или продолжить использование приложения без верификации.',
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (context) => const MainNavigationPage()),
                );
              },
              child: const Text('Продолжить без верификации',
                  style: TextStyle(fontSize: 14)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (context) => ResubmitVerificationPage(
                      previousRejectionReason: reason,
                    ),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                minimumSize: Size.zero,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: const Text('Подать заново'),
            ),
          ],
        ),
      ),
    );
  }

  void _skipVerification() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Пропустить верификацию?'),
        content: const Text(
          'Вы сможете пройти верификацию позже из настроек профиля. Без верификации некоторые функции могут быть ограничены.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .update({
                  'verificationStatus': 'notSubmitted',
                });
              }
              
              if (mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const MainNavigationPage()),
                  (route) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              minimumSize: Size.zero,
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: const Text('Пропустить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 40),
              
              ScaleTransition(
                scale: _pulseAnimation,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    color: scheme.primary.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.hourglass_empty_rounded,
                    size: 52,
                    color: scheme.primary,
                  ),
                ),
              ),

              const SizedBox(height: 36),

              Text(
                'Проверка документов',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: scheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              Text(
                'Ваши документы отправлены на проверку модератору. Это может занять до 24 часов.',
                style: TextStyle(
                  fontSize: 15,
                  color: scheme.onSurface.withOpacity(0.55),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 36),

              _buildInfoCard(
                icon: Icons.security_rounded,
                title: 'Безопасность',
                description:
                    'Ваши данные надёжно защищены и не будут переданы третьим лицам',
                color: AppColors.success,
              ),

              const SizedBox(height: 12),

              _buildInfoCard(
                icon: Icons.schedule_rounded,
                title: 'Время проверки',
                description: 'Обычно проверка занимает от 2 до 24 часов',
                color: AppColors.info,
              ),

              const SizedBox(height: 12),

              _buildInfoCard(
                icon: Icons.notifications_active_rounded,
                title: 'Уведомление',
                description: 'Мы сообщим вам о результате проверки',
                color: AppColors.warning,
              ),

              const SizedBox(height: 36),

              Column(
                children: [
                  Text(
                    'Не хотите ждать?',
                    style: TextStyle(
                      fontSize: 14,
                      color: scheme.onSurface.withOpacity(0.55),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  TextButton(
                    onPressed: _skipVerification,
                    child: const Text(
                      'Пропустить верификацию',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: scheme.onSurface.withOpacity(0.55),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}