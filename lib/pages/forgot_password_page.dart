import 'dart:convert';

import 'package:dating_app/config/api_config.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/app_button.dart';
import 'package:dating_app/widgets/password_requirements.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// Единый бренд-акцент из темы — без дублирования hex-значений по страницам.
const _kPrimary = AppColors.brand;

enum _Step { email, code, password }

/// Сброс пароля в 3 шага: e-mail → проверка 6-значного кода → новый пароль.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  _Step _step = _Step.email;
  bool _loading = false;
  bool _passVisible = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl.text = widget.initialEmail ?? '';
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red.shade600 : null,
    ));
  }

  String get _email => _emailCtrl.text.trim().toLowerCase();

  Future<Map<String, dynamic>?> _post(Uri uri, Map<String, dynamic> body) async {
    try {
      final r = await http.post(uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body));
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      data['_ok'] = r.statusCode == 200 && data['success'] == true;
      return data;
    } catch (e) {
      _toast('Нет связи с сервером. Запущен ли бэкенд? ($e)', error: true);
      return null;
    }
  }

  // Шаг 1 — отправить код
  Future<void> _sendCode() async {
    if (!_email.contains('@') || !_email.contains('.')) {
      _toast('Введите корректный e-mail', error: true);
      return;
    }
    setState(() => _loading = true);
    final data = await _post(ApiConfig.sendCodeUri(), {'email': _email});
    if (mounted) setState(() => _loading = false);
    if (data == null) return;
    if (data['_ok'] == true) {
      setState(() => _step = _Step.code);
      _toast('Код отправлен на $_email');
    } else {
      _toast(_err(data['error']), error: true);
    }
  }

  // Шаг 2 — проверить код (не «съедая» его)
  Future<void> _verifyCode() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 4) {
      _toast('Введите код из письма', error: true);
      return;
    }
    setState(() => _loading = true);
    final data =
        await _post(ApiConfig.verifyResetCodeUri(), {'email': _email, 'code': code});
    if (mounted) setState(() => _loading = false);
    if (data == null) return;
    if (data['_ok'] == true) {
      setState(() => _step = _Step.password);
      _toast('Код подтверждён');
    } else {
      _toast(_err(data['error']), error: true);
    }
  }

  // Шаг 3 — сменить пароль
  Future<void> _resetPassword() async {
    final pass = _passCtrl.text;
    if (!PasswordRules.isValid(pass)) {
      _toast('Пароль не соответствует требованиям', error: true);
      return;
    }
    if (pass != _confirmCtrl.text) {
      _toast('Пароли не совпадают', error: true);
      return;
    }
    setState(() => _loading = true);
    final data = await _post(ApiConfig.resetPasswordUri(),
        {'email': _email, 'code': _codeCtrl.text.trim(), 'newPassword': pass});
    if (mounted) setState(() => _loading = false);
    if (data == null) return;
    if (data['_ok'] == true) {
      _toast('Пароль изменён. Проверьте почту.');
      await Future.delayed(const Duration(milliseconds: 800));
      if (mounted) Navigator.pop(context);
    } else {
      _toast(_err(data['error']), error: true);
    }
  }

  String _err(dynamic c) {
    switch (c) {
      case 'invalid_email':
        return 'Некорректный e-mail';
      case 'rate_limited':
        return 'Слишком часто. Попробуйте позже';
      case 'code_not_found':
        return 'Сначала запросите код';
      case 'code_expired':
        return 'Код истёк, запросите новый';
      case 'invalid_code':
        return 'Неверный код';
      case 'too_many_attempts':
        return 'Слишком много попыток';
      case 'reset_failed':
        return 'Сервер не смог сменить пароль (проверьте бэкенд)';
      case 'invalid_input':
        return 'Проверьте поля';
      default:
        return 'Ошибка: $c';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titles = {
      _Step.email: 'Восстановление доступа',
      _Step.code: 'Введите код',
      _Step.password: 'Новый пароль',
    };
    final subs = {
      _Step.email: 'Введите e-mail — пришлём 6-значный код.',
      _Step.code: 'Мы отправили 6-значный код на $_email.',
      _Step.password: 'Придумайте новый пароль и повторите его.',
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Сброс пароля'),
        backgroundColor: scheme.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(titles[_step]!,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(subs[_step]!,
                  style: TextStyle(color: scheme.onSurface.withOpacity(0.6))),
              const SizedBox(height: 20),

              if (_step == _Step.email)
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),

              if (_step == _Step.code)
                TextField(
                  controller: _codeCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Код из письма',
                    prefixIcon: Icon(Icons.pin_rounded),
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),

              if (_step == _Step.password) ...[
                TextField(
                  controller: _passCtrl,
                  obscureText: !_passVisible,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Новый пароль',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(_passVisible
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded),
                      onPressed: () =>
                          setState(() => _passVisible = !_passVisible),
                    ),
                  ),
                ),
                PasswordRequirements(password: _passCtrl.text),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: !_passVisible,
                  decoration: const InputDecoration(
                    labelText: 'Повторите пароль',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
              ],

              const SizedBox(height: 22),
              AppButton(
                label: _step == _Step.email
                    ? 'Отправить код'
                    : _step == _Step.code
                        ? 'Подтвердить код'
                        : 'Сменить пароль',
                loading: _loading,
                onPressed: _step == _Step.email
                    ? _sendCode
                    : _step == _Step.code
                        ? _verifyCode
                        : _resetPassword,
              ),
              if (_step == _Step.code) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _loading ? null : _sendCode,
                  style: TextButton.styleFrom(foregroundColor: _kPrimary),
                  child: const Text('Отправить код повторно'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
