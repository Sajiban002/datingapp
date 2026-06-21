
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/document_verification_service.dart';
import 'package:dating_app/services/image_picker_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dating_app/services/verification_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/screen_security.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

enum VerificationMode { auto, manual }

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key, this.mode = VerificationMode.auto});
  final VerificationMode mode;

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  final _service = VerificationService();
  final _imagePicker = ImagePickerService();
  final _docCheck = DocumentVerificationService();

  dynamic _selfie;
  dynamic _document;
  bool _sending = false;
  bool _checking = false;
  IdentityCheckResult? _autoCheck;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> _pickSelfie() async {
    final file = await _imagePicker.pickImageFromCamera();
    if (file != null) {
      setState(() {
        _selfie = file;
        _autoCheck = null;
      });
    }
  }

  Future<void> _pickDocument() async {
    if (kIsWeb) {
      final file = await _imagePicker.pickImageFromGallery();
      if (file != null) setState(() { _document = file; _autoCheck = null; });
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36, height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.photo_library_outlined,
                      color: scheme.onSurface),
                  title: const Text('Выбрать из галереи'),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
                ListTile(
                  leading: Icon(Icons.camera_alt_outlined,
                      color: scheme.onSurface),
                  title: const Text('Сфотографировать'),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (source == null) return;
    final file = source == ImageSource.gallery
        ? await _imagePicker.pickImageFromGallery()
        : await _imagePicker.pickImageFromCamera();
    if (file != null) setState(() { _document = file; _autoCheck = null; });
  }

  Future<void> _runAutoCheck() async {
    if (kIsWeb) {
      _toast(
        'Авто-проверка работает только на телефоне.',
        isError: true,
      );
      return;
    }
    if (_document == null || _selfie == null) {
      _toast('Сначала добавьте оба фото', isError: true);
      return;
    }
    setState(() => _checking = true);
    try {
      final docFile = _document as File;
      final selfieFile = _selfie as File;

      // Проверяем по самому документу: имя считывается с паспорта, лицо
      // ищется и на селфи, и на фото в документе. Ник аккаунта не участвует.
      final res = await _docCheck.verifyIdentity(
        selfiePath: selfieFile.path,
        documentPath: docFile.path,
      );

      if (!mounted) return;
      setState(() => _autoCheck = res);
    } catch (e, st) {
      AppLogger.e('Verification', 'auto check failed', error: e, stackTrace: st);
      if (mounted) _toast('Ошибка авто-проверки: $e', isError: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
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
    final initialIndex = widget.mode == VerificationMode.manual ? 1 : 0;
    return DefaultTabController(
      length: 2,
      initialIndex: initialIndex,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.mode == VerificationMode.manual
              ? 'Ручная проверка'
              : 'Быстрая проверка'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.bolt_rounded), text: 'Авто (10 мин)'),
              Tab(icon: Icon(Icons.person_rounded), text: 'Ручная (24 ч)'),
            ],
          ),
        ),
        body: StreamBuilder<VerificationStatus>(
          stream: _service.watchStatus(_uid),
          builder: (context, snapshot) {
            final status = snapshot.data ?? VerificationStatus.notSubmitted;
            switch (status) {
              case VerificationStatus.pending:
                return _pendingView();
              case VerificationStatus.autoPending:
                return _autoPendingView();
              case VerificationStatus.approved:
                return _approvedView();
              case VerificationStatus.rejected:
                return _rejectedView();
              case VerificationStatus.notSubmitted:
                return TabBarView(
                  children: [
                    _autoFormView(),
                    _formView(),
                  ],
                );
            }
          },
        ),
      ),
    );
  }

  Widget _autoFormView() {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final canSubmit =
        _selfie != null && _document != null && _autoCheck != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Авто-верификация',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Имя считывается прямо с документа, а лицо на селфи сверяется '
            'с фото в паспорте. Если всё сходится — синяя галочка '
            'добавляется сразу, без участия модератора.',
            style: TextStyle(
                fontSize: 14, color: secondary, height: 1.45),
          ),
          const SizedBox(height: 22),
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
          const SizedBox(height: 14),
          if (!kIsWeb) _buildAutoCheckBlock(),
          if (kIsWeb) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppColors.warning.withOpacity(0.3)),
              ),
              child: Text(
                'Авто-проверка работает только на телефоне. '
                'Запусти приложение на Android-устройстве.',
                style: TextStyle(
                    fontSize: 13, color: secondary, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed:
                (canSubmit && !_sending) ? _submitAuto : null,
            icon: _sending
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.bolt_rounded),
            label: Text(_sending
                ? 'Отправляем…'
                : 'Отправить на авто-проверку'),
          ),
          const SizedBox(height: 10),
          Text(
            canSubmit
                ? 'Результат проверки появится сразу после отправки.'
                : 'Сначала добавь оба фото и нажми «Запустить проверку».',
            style:
                TextStyle(fontSize: 12.5, color: secondary, height: 1.4),
          ),
        ],
      ),
    );
  }

  Future<void> _submitAuto() async {
    if (_selfie == null || _document == null || _autoCheck == null) return;
    setState(() => _sending = true);
    try {
      // Если админ отключил ML в панели — отправляем как ручную заявку,
      // чтобы пользователь не висел в pending без результата.
      final mlEnabled = await _docCheck.isMlEnabled();
      if (!mlEnabled) {
        await _service.submitRequest(
          userId: _uid,
          selfie: _selfie,
          document: _document,
        );
        if (!mounted) return;
        _toast('Авто-проверка временно отключена. '
            'Заявка отправлена на ручную модерацию.');
        setState(() {
          _selfie = null;
          _document = null;
          _autoCheck = null;
        });
        return;
      }

      final r = _autoCheck!;
      await _service.submitAutoRequest(
        userId: _uid,
        selfie: _selfie,
        document: _document,
        autoCheckPassed: r.passed,
        verifiedName: r.extractedName,
        autoCheckData: {
          'extractedName': r.extractedName,
          'faceSimilarity': double.parse(r.faceSimilarity.toStringAsFixed(3)),
          'selfieFaces': r.selfieFaces,
          'documentFaces': r.documentFaces,
          'recognizedText': r.documentText.length > 1000
              ? r.documentText.substring(0, 1000)
              : r.documentText,
        },
      );
      if (!mounted) return;
      _toast(r.passed
          ? 'Проверка пройдена. Синяя галочка добавлена.'
          : 'Проверка не пройдена. ${r.reason ?? ''}'.trim(),
          isError: !r.passed);
      setState(() {
        _selfie = null;
        _document = null;
        _autoCheck = null;
      });
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось отправить: $e', isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _autoPendingView() {
    return _AutoPendingView(
      uid: _uid,
      service: _service,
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
          const SizedBox(height: 14),
          if (!kIsWeb) _buildAutoCheckBlock(),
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

  Widget _buildAutoCheckBlock() {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final result = _autoCheck;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded,
                  color: AppColors.brand, size: 20),
              const SizedBox(width: 8),
              Text(
                'Проверка по документу',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Имя считывается с самого документа, а лицо на селфи сверяется '
            'с фото в паспорте. Имя аккаунта в проверке не участвует.',
            style: TextStyle(fontSize: 12.5, color: secondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _checking ? null : _runAutoCheck,
              icon: _checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search_rounded, size: 18),
              label: Text(_checking ? 'Проверяем…' : 'Запустить проверку'),
            ),
          ),
          if (result != null) ...[
            const SizedBox(height: 12),
            Divider(color: dividerColor),
            const SizedBox(height: 10),
            _resultLine(
              ok: result.hasName,
              title: result.hasName
                  ? 'Имя с документа: ${result.extractedName}'
                  : 'Имя на документе не распознано',
            ),
            const SizedBox(height: 8),
            _resultLine(
              ok: result.hasSelfieFace,
              title: result.hasSelfieFace
                  ? 'На селфи одно лицо'
                  : (result.selfieFaces == 0
                      ? 'Лицо на селфи не найдено'
                      : 'На селфи несколько лиц'),
            ),
            const SizedBox(height: 8),
            _resultLine(
              ok: result.hasDocumentFace,
              title: result.hasDocumentFace
                  ? 'Фото лица в документе найдено'
                  : 'Фото лица в документе не найдено',
            ),
            if (result.hasSelfieFace && result.hasDocumentFace) ...[
              const SizedBox(height: 8),
              _resultLine(
                ok: result.faceSimilarity >=
                    DocumentVerificationService.faceMatchHint,
                title: 'Похожесть лиц',
                detail: '${(result.faceSimilarity * 100).round()}%',
              ),
            ],
            if (result.documentText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Распознанный текст:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                result.documentText.length > 240
                    ? '${result.documentText.substring(0, 240)}…'
                    : result.documentText,
                style: TextStyle(
                  fontSize: 12,
                  color: secondary,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _resultLine({
    required bool ok,
    required String title,
    String? detail,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
          color: ok ? AppColors.success : AppColors.error,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
        ),
        if (detail != null && detail.isNotEmpty)
          Text(
            detail,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withOpacity(0.6),
            ),
          ),
      ],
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

class _AutoPendingView extends StatefulWidget {
  const _AutoPendingView({required this.uid, required this.service});
  final String uid;
  final VerificationService service;

  @override
  State<_AutoPendingView> createState() => _AutoPendingViewState();
}

class _AutoPendingViewState extends State<_AutoPendingView> {
  Timer? _timer;
  DateTime? _eta;
  bool _claiming = false;

  @override
  void initState() {
    super.initState();
    ScreenSecurity.enable(); // запрет скриншотов экрана верификации (документы)
    _loadEta();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _maybeClaim();
    });
  }

  Future<void> _loadEta() async {
    final doc = await FirebaseFirestore.instance
        .collection('verification_requests')
        .doc(widget.uid)
        .get();
    final ts = doc.data()?['autoApproveAt'];
    if (ts is Timestamp && mounted) {
      setState(() => _eta = ts.toDate());
    }
  }

  Future<void> _maybeClaim() async {
    if (_eta == null || _claiming) return;
    if (DateTime.now().isBefore(_eta!)) return;
    _claiming = true;
    await widget.service.claimAutoApproval(widget.uid);
    _claiming = false;
  }

  @override
  void dispose() {
    ScreenSecurity.disable();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final eta = _eta;
    final left = eta == null
        ? Duration.zero
        : eta.difference(DateTime.now());
    final mins = left.inMinutes < 0 ? 0 : left.inMinutes;
    final secs = left.inSeconds.remainder(60) < 0
        ? 0
        : left.inSeconds.remainder(60);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.brand.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.bolt_rounded,
                  color: AppColors.brand, size: 40),
            ),
            const SizedBox(height: 18),
            Text(
              'Идёт авто-проверка',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Документ распознаётся и сверяется с твоими данными. '
              'Результат появится автоматически.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, color: secondary, height: 1.45),
            ),
            const SizedBox(height: 22),
            if (eta != null)
              Text(
                left.inSeconds <= 0
                    ? 'Готово, обновляем…'
                    : 'Осталось: $minsм $secsс',
                style: TextStyle(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _claiming ? null : _maybeClaim,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Проверить статус'),
            ),
          ],
        ),
      ),
    );
  }
}
