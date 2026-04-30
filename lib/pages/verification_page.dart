
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/image_picker_service.dart';
import 'package:dating_app/services/verification_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key});

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  final _service = VerificationService();
  final _imagePicker = ImagePickerService();

  dynamic _selfie;
  dynamic _document;
  bool _sending = false;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> _pickSelfie() async {
    final file = await _imagePicker.pickImageFromCamera();
    if (file != null) setState(() => _selfie = file);
  }

  Future<void> _pickDocument() async {
    final file = await _imagePicker.pickImageFromGallery();
    if (file != null) setState(() => _document = file);
  }

  Future<void> _submit() async {
    if (_selfie == null || _document == null) {
      _toast('Добавьте селфи и документ', isError: true);
      return;
    }
    setState(() => _sending = true);
    try {
      await _service.submitRequest(
        userId: _uid,
        selfie: _selfie,
        document: _document,
      );
      if (mounted) _toast('Заявка отправлена');
      setState(() {
        _selfie = null;
        _document = null;
      });
    } catch (e, st) {
      AppLogger.e('Verification', 'submit failed', error: e, stackTrace: st);
      if (mounted) _toast('Не удалось отправить: $e', isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resetAndRetry() async {
    await _service.resetToNotSubmitted(_uid);
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(color: scheme.surface),
        ),
        backgroundColor:
            isError ? AppColors.error : scheme.onSurface,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Верификация')),
      body: StreamBuilder<VerificationStatus>(
        stream: _service.watchStatus(_uid),
        builder: (context, snapshot) {
          final status = snapshot.data ?? VerificationStatus.notSubmitted;
          switch (status) {
            case VerificationStatus.pending:
              return _pendingView();
            case VerificationStatus.approved:
              return _approvedView();
            case VerificationStatus.rejected:
              return _rejectedView();
            case VerificationStatus.notSubmitted:
              return _formView();
          }
        },
      ),
    );
  }

  Widget _formView() {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Подтвердите, что это вы',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Нужно селфи и фото документа, удостоверяющего личность. '
            'Данные видит только администратор, они не публикуются в профиле.',
            style: TextStyle(
              fontSize: 14,
              color: secondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 28),
          _pickerCard(
            title: 'Селфи',
            hint: 'Сделать фото камерой',
            icon: Icons.camera_alt_outlined,
            image: _selfie,
            onTap: _pickSelfie,
          ),
          const SizedBox(height: 14),
          _pickerCard(
            title: 'Документ',
            hint: 'Паспорт или удостоверение',
            icon: Icons.badge_outlined,
            image: _document,
            onTap: _pickDocument,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _sending ? null : _submit,
            child: _sending
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text('Отправить на проверку'),
          ),
          const SizedBox(height: 12),
          Text(
            'Проверка занимает до 24 часов. Вы получите уведомление в приложении.',
            style: TextStyle(
              fontSize: 13,
              color: muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickerCard({
    required String title,
    required String hint,
    required IconData icon,
    required dynamic image,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 170,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: dividerColor),
          image: image != null
              ? DecorationImage(
                  image: kIsWeb
                      ? MemoryImage(image as Uint8List)
                      : FileImage(image as File) as ImageProvider,
                  fit: BoxFit.cover,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: image == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 28, color: muted),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    style: TextStyle(
                      fontSize: 13,
                      color: secondary,
                    ),
                  ),
                ],
              )
            : Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: AppColors.overlay,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.edit,
                        size: 16, color: Colors.white),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _pendingView() {
    return _statusView(
      icon: Icons.hourglass_empty,
      iconColor: AppColors.warning,
      title: 'Заявка на рассмотрении',
      message:
          'Мы проверяем ваши документы. Обычно это занимает до 24 часов. '
          'Вы получите уведомление, как только решение будет принято.',
    );
  }

  Widget _approvedView() {
    return _statusView(
      icon: Icons.verified,
      iconColor: AppColors.success,
      title: 'Вы верифицированы',
      message:
          'Значок подтверждения теперь отображается в вашем профиле. '
          'Пользователи будут больше доверять вам.',
    );
  }

  Widget _rejectedView() {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(_uid)
          .get(),
      builder: (context, snap) {
        final notes = snap.data?.data()?['verificationNotes'] as String?;
        return _statusView(
          icon: Icons.error_outline,
          iconColor: AppColors.error,
          title: 'Заявка отклонена',
          message: notes?.isNotEmpty == true
              ? 'Причина: $notes'
              : 'К сожалению, проверка не пройдена. '
                  'Пожалуйста, загрузите более чёткие фотографии.',
          action: OutlinedButton(
            onPressed: _resetAndRetry,
            child: const Text('Попробовать снова'),
          ),
        );
      },
    );
  }

  Widget _statusView({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String message,
    Widget? action,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: iconColor),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: secondary,
                height: 1.45,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 24),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
