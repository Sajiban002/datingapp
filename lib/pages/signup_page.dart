import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/config/api_config.dart';
import 'package:dating_app/pages/login_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/app_button.dart';
import 'package:dating_app/widgets/password_requirements.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const _kPrimary = Color(0xFFFF5A5F);

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _verificationCodeController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  bool _isLoading = false;
  bool _codeSent = false;
  bool _codeVerified = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _verificationCodeController.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? AppColors.error : Colors.black87,
      ),
    );
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return 'Слишком слабый пароль';
      case 'email-already-in-use':
        return 'Email уже зарегистрирован';
      case 'invalid-email':
        return 'Неверный формат email';
      default:
        return e.message ?? 'Произошла ошибка';
    }
  }

  Future<void> _sendVerificationCode() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        ApiConfig.sendCodeUri(),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email}),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() => _codeSent = true);
        _toast('Код отправлен на $email');
      } else {
        _toast(data['error'] ?? 'Ошибка отправки кода', isError: true);
      }
    } catch (e) {
      _toast('Ошибка связи с сервером: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyCode() async {
    final email = _emailController.text.trim();
    final code = _verificationCodeController.text.trim();
    if (code.length != 6) {
      _toast('Код должен содержать 6 цифр', isError: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        ApiConfig.verifyCodeUri(),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email, 'code': code}),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() => _codeVerified = true);
        _toast('Email подтверждён');
      } else {
        _toast(data['error'] ?? 'Неверный код', isError: true);
      }
    } catch (e) {
      _toast('Ошибка проверки кода: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signUp() async {
    if (!_codeVerified) {
      _toast('Сначала подтвердите email', isError: true);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_passwordController.text != _confirmPasswordController.text) {
      _toast('Пароли не совпадают', isError: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      if (userCredential.user != null && mounted) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userCredential.user!.uid)
            .set({
          'name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'createdAt': FieldValue.serverTimestamp(),
          'isEmailVerified': true,
          'isProfileComplete': false,
        });
        _toast('Аккаунт создан');
        await Future.delayed(const Duration(milliseconds: 400));
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const ProfileSetupPage()),
            (route) => false,
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _toast(_mapAuthError(e), isError: true);
      try {
        await FirebaseAuth.instance.currentUser?.delete();
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  VoidCallback? get _primaryAction {
    if (_isLoading) return null;
    if (!_codeSent) return _sendVerificationCode;
    if (!_codeVerified) return _verifyCode;
    return _signUp;
  }

  String get _primaryLabel {
    if (!_codeSent) return 'Отправить код';
    if (!_codeVerified) return 'Подтвердить email';
    return 'Создать аккаунт';
  }

  String get _heroSubtitle {
    if (_codeVerified) return 'Email подтверждён — придумайте пароль';
    if (_codeSent) return 'Введите код из письма';
    return 'Несколько шагов и вы в приложении';
  }

  int get _step {
    if (_codeVerified) return 3;
    if (_codeSent) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: scheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: _FadeIn(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
                24, 8, 24, MediaQuery.of(context).viewInsets.bottom + 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                            Icons.local_fire_department_rounded,
                            color: _kPrimary,
                            size: 30),
                      ),
                      const Spacer(),
                      _StepDots(step: _step),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Создать аккаунт',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _heroSubtitle,
                    style: TextStyle(
                      fontSize: 15,
                      color: scheme.onSurface.withOpacity(0.5),
                    ),
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _nameController,
                    enabled: !_codeSent,
                    decoration: _dec('Имя', Icons.person_outline_rounded),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Введите имя';
                      if (v.length < 2) return 'Минимум 2 символа';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !_codeSent,
                    decoration: _dec('Email', Icons.mail_outline_rounded),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Введите email';
                      if (!v.contains('@')) return 'Введите корректный email';
                      return null;
                    },
                  ),
                  if (_codeSent && !_codeVerified) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _verificationCodeController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: _dec('Код из письма (6 цифр)',
                              Icons.shield_outlined)
                          .copyWith(counterText: ''),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Введите код';
                        if (v.length != 6) return 'Нужно 6 цифр';
                        return null;
                      },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isLoading ? null : _sendVerificationCode,
                        style: TextButton.styleFrom(foregroundColor: _kPrimary),
                        child: const Text('Отправить повторно',
                            style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ],
                  if (_codeVerified) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: !_isPasswordVisible,
                      onChanged: (_) => setState(() {}),
                      decoration:
                          _dec('Пароль', Icons.lock_outline_rounded).copyWith(
                        suffixIcon: _eye(_isPasswordVisible,
                            () => setState(() =>
                                _isPasswordVisible = !_isPasswordVisible)),
                      ),
                      validator: (v) {
                        final pw = v ?? '';
                        if (pw.isEmpty) return 'Введите пароль';
                        if (!PasswordRules.isValid(pw)) {
                          return 'Пароль не соответствует требованиям';
                        }
                        return null;
                      },
                    ),
                    PasswordRequirements(password: _passwordController.text),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: !_isConfirmPasswordVisible,
                      decoration: _dec('Повторите пароль',
                              Icons.lock_outline_rounded)
                          .copyWith(
                        suffixIcon: _eye(
                            _isConfirmPasswordVisible,
                            () => setState(() => _isConfirmPasswordVisible =
                                !_isConfirmPasswordVisible)),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Подтвердите пароль';
                        if (v != _passwordController.text) {
                          return 'Пароли не совпадают';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 24),
                  AppButton(
                    label: _primaryLabel,
                    onPressed: _primaryAction,
                    loading: _isLoading,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Уже есть аккаунт?',
                          style: TextStyle(
                              color: scheme.onSurface.withOpacity(0.5),
                              fontSize: 14)),
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () => Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const LoginPage()),
                                ),
                        style: TextButton.styleFrom(foregroundColor: _kPrimary),
                        child: const Text('Войти',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _eye(bool visible, VoidCallback onTap) {
    return IconButton(
      icon: Icon(
        visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
        size: 20,
      ),
      onPressed: onTap,
    );
  }

  InputDecoration _dec(String hint, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle:
          TextStyle(color: scheme.onSurface.withOpacity(0.4), fontSize: 15),
      prefixIcon:
          Icon(icon, color: scheme.onSurface.withOpacity(0.4), size: 20),
      filled: true,
      fillColor: scheme.onSurface.withOpacity(0.04),
      border: border(Colors.transparent, 0),
      enabledBorder: border(Colors.transparent, 0),
      disabledBorder: border(Colors.transparent, 0),
      focusedBorder: border(_kPrimary, 1.5),
      errorBorder: border(AppColors.error, 1),
      focusedErrorBorder: border(AppColors.error, 1.5),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }
}

/// Индикатор шага: три полоски, активная — длиннее.
class _StepDots extends StatelessWidget {
  const _StepDots({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withOpacity(0.15);
    return Row(
      children: List.generate(3, (i) {
        final active = i + 1 == step;
        final done = i + 1 < step;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 22 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: done || active ? _kPrimary : muted,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}

/// Плавное появление контента при входе на экран.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 16), child: c),
      ),
      child: child,
    );
  }
}
