
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/pages/verification_pending_page.dart';

class ResubmitVerificationPage extends StatefulWidget {
  final String? previousRejectionReason;
  
  const ResubmitVerificationPage({
    super.key,
    this.previousRejectionReason,
  });

  @override
  State<ResubmitVerificationPage> createState() => _ResubmitVerificationPageState();
}

class _ResubmitVerificationPageState extends State<ResubmitVerificationPage> {
  final _storageService = StorageService();
  final _imagePicker = ImagePicker();
  
  bool _isLoading = false;
  dynamic _verificationSelfie;
  dynamic _verificationDocument;

  Future<void> _pickVerificationSelfie() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      
      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() => _verificationSelfie = bytes);
        } else {
          setState(() => _verificationSelfie = File(image.path));
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе фото: $e', isError: true);
    }
  }

  Future<void> _pickVerificationDocument() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      
      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() => _verificationDocument = bytes);
        } else {
          setState(() => _verificationDocument = File(image.path));
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе документа: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  Future<void> _submitVerification() async {
    if (_verificationSelfie == null && _verificationDocument == null) {
      _showSnackBar('Загрузите хотя бы один документ', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Пользователь не авторизован');

      String? verificationSelfieUrl;
      String? verificationDocumentUrl;
      
      _showSnackBar('Загрузка документов...');
      
      if (_verificationSelfie != null) {
        verificationSelfieUrl = await _storageService.uploadVerificationDocument(
          user.uid, 
          _verificationSelfie!, 
          'selfie'
        );
      }
      
      if (_verificationDocument != null) {
        verificationDocumentUrl = await _storageService.uploadVerificationDocument(
          user.uid, 
          _verificationDocument!, 
          'document'
        );
      }

      final batch = FirebaseFirestore.instance.batch();
      
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      
      batch.update(userRef, {
        'verificationStatus': 'pending',
        'verificationSubmittedAt': FieldValue.serverTimestamp(),
        'verificationNotes': FieldValue.delete(), 
      });

      final verificationRef = FirebaseFirestore.instance
          .collection('verification_requests')
          .doc(user.uid);
      
      batch.set(verificationRef, {
        'userId': user.uid,
        if (verificationSelfieUrl != null) 'selfieUrl': verificationSelfieUrl,
        if (verificationDocumentUrl != null) 'documentUrl': verificationDocumentUrl,
        'status': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'reviewedBy': null,
        'reviewNotes': null,
      }, SetOptions(merge: true));

      await batch.commit();

      if (mounted) {
        _showSnackBar('✅ Документы отправлены на проверку!');
        await Future.delayed(const Duration(milliseconds: 500));
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const VerificationPendingPage()),
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Ошибка отправки документов: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withOpacity(0.55);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Верификация профиля'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.previousRejectionReason != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppColors.warning.withOpacity(0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.warning),
                        const SizedBox(width: 8),
                        Text(
                          'Предыдущая попытка отклонена',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Причина: ${widget.previousRejectionReason}',
                      style: TextStyle(color: scheme.onSurface.withOpacity(0.75)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.info.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.info.withOpacity(0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded,
                      color: AppColors.info, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Требования к документам',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '• Фото лица должно быть чётким\n'
                          '• Документ должен быть читаемым\n'
                          '• Все данные должны быть видны\n'
                          '• Фото не должны быть отредактированы',
                          style: TextStyle(
                              color: scheme.onSurface.withOpacity(0.7),
                              fontSize: 13,
                              height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            Text(
              'Фото вашего лица',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Сделайте селфи для подтверждения личности',
              style: TextStyle(fontSize: 14, color: muted),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickVerificationSelfie,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                  image: _verificationSelfie != null
                      ? DecorationImage(
                            image: kIsWeb
                                ? MemoryImage(_verificationSelfie as Uint8List)
                                : FileImage(_verificationSelfie as File) as ImageProvider,
                            fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: _verificationSelfie == null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.camera_alt_rounded,
                                  size: 44,
                                  color: scheme.onSurface.withOpacity(0.3)),
                              const SizedBox(height: 8),
                              Text(
                                'Сделать селфи',
                                style: TextStyle(color: muted),
                              ),
                            ],
                          ),
                        )
                      : Stack(
                          children: [
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.edit, color: Colors.white, size: 20),
                              ),
                            ),
                          ],
                        ),
              ),
            ),

            const SizedBox(height: 32),

            Text(
              'Документ, удостоверяющий личность',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Паспорт или свидетельство о рождении',
              style: TextStyle(fontSize: 14, color: muted),
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickVerificationDocument,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                  image: _verificationDocument != null
                      ? DecorationImage(
                            image: kIsWeb
                                ? MemoryImage(_verificationDocument as Uint8List)
                                : FileImage(_verificationDocument as File) as ImageProvider,
                            fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: _verificationDocument == null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.badge_outlined,
                                  size: 44,
                                  color: scheme.onSurface.withOpacity(0.3)),
                              const SizedBox(height: 8),
                              Text(
                                'Загрузить документ',
                                style: TextStyle(color: muted),
                              ),
                            ],
                          ),
                        )
                      : Stack(
                          children: [
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.edit, color: Colors.white, size: 20),
                              ),
                            ),
                          ],
                        ),
              ),
            ),

            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitVerification,
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text('Отправить на проверку'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}