
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/constants/colors.dart';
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
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange[700], size: 28),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Верификация отклонена',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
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
                  color: Colors.orange[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Причина отклонения:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange[900],
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      reason,
                      style: TextStyle(
                        color: Colors.orange[900],
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Вы можете подать документы повторно или продолжить использование приложения без верификации.',
                style: TextStyle(fontSize: 14, color: Colors.black87),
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
              child: Text(
                'Продолжить без верификации',
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14,
                ),
              ),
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
                backgroundColor: hexToColor('#FF0D45'),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Подать заново',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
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
              backgroundColor: hexToColor('#FF0D45'),
            ),
            child: const Text('Пропустить', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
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
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: hexToColor('#FF0D45').withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.hourglass_empty_rounded,
                    size: 60,
                    color: hexToColor('#FF0D45'),
                  ),
                ),
              ),
              
              const SizedBox(height: 40),
              
              const Text(
                'Проверка документов',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 16),
              
              Text(
                'Ваши документы отправлены на проверку модератору. Это может занять до 24 часов.',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 40),
              
              _buildInfoCard(
                icon: Icons.security,
                title: 'Безопасность',
                description: 'Ваши данные надежно защищены и не будут переданы третьим лицам',
                color: Colors.green,
              ),
              
              const SizedBox(height: 16),
              
              _buildInfoCard(
                icon: Icons.schedule,
                title: 'Время проверки',
                description: 'Обычно проверка занимает от 2 до 24 часов',
                color: Colors.blue,
              ),
              
              const SizedBox(height: 16),
              
              _buildInfoCard(
                icon: Icons.notifications_active,
                title: 'Уведомление',
                description: 'Мы сообщим вам о результате проверки',
                color: Colors.orange,
              ),
              
              const SizedBox(height: 40),
              
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Text(
                      'Не хотите ждать?',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _skipVerification,
                      child: Text(
                        'Пропустить верификацию',
                        style: TextStyle(
                          color: hexToColor('#FF0D45'),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey[700],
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