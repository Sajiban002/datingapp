import 'dart:convert';

import 'package:dating_app/config/api_config.dart';
import 'package:dating_app/widgets/app_button.dart';
import 'package:dating_app/widgets/password_requirements.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const _kPrimary = Color(0xFFFF5A5F);

/// Сброс пароля по 6-значному коду на e-mail.
/// Шаг 1 — ввод e-mail и отправка кода.
/// Шаг 2 — ввод кода и нового пароля → смена через бэкенд → письмо-уведомление.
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

  bool _codeSent = false;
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
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.red.shade600 : null,
      ),
    );
  }

  Future<void> _sendCode() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@') || !email.contains('.')) {
      _toast('Введите корректный e-mail', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await http.post(
        ApiConfig.sendCodeUri(),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 200 && data['success'] == true) {
        setState(() => _codeSent = true);
        _toast('Код отправлен на $email');
      } else {
        _toast(_errText(data['error']), error: true);
      }
    } catch (e) {
      _toast('Ошибка отправки кода: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final code = _codeCtrl.text.trim();
    final pass = _passCtrl.text;
    if (code.length < 4) {
      _toast('Введите код из письма', error: true);
      return;
    }
    if (!PasswordRules.isValid(pass)) {
      _toast('Пароль не соответствует требованиям', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await http.post(
        ApiConfig.resetPasswordUri(),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'code': code, 'newPassword': pass}),
      );
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 200 && data['success'] == true) {
        if (!mounted) return;
        _toast('Пароль изменён. Проверьте почту.');
        await Future.delayed(const Duration(milliseconds: 700));
        if (mounted) Navigator.pop(context);
      } else {
        _toast(_errText(data['error']), error: true);
      }
    } catch (e) {
      _toast('Ошибка смены пароля: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errText(dynamic code) {
    switch (code) {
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
        return 'Не удалось сменить пароль';
      case 'invalid_input':
        return 'Проверьте поля';
      default:
        return 'Ошибка: $code';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
              Text(
                _codeSent ? 'Введите код и новый пароль' : 'Восстановление доступа',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _codeSent
                    ? 'Мы отправили 6-значный код на ваш e-mail.'
                    : 'Введите e-mail — пришлём 6-значный код для смены пароля.',
                style: TextStyle(color: scheme.onSurface.withOpacity(0.6)),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _emailCtrl,
                enabled: !_codeSent,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_codeSent) ...[
                const SizedBox(height: 14),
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
                const SizedBox(height: 14),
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
              ],
              const SizedBox(height: 22),
              AppButton(
                label: _codeSent ? 'Сменить пароль' : 'Отправить код',
                loading: _loading,
                onPressed: _codeSent ? _resetPassword : _sendCode,
              ),
              if (_codeSent) ...[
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
