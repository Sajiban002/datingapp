
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/login_page.dart';
import 'package:dating_app/pages/profile_setup_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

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

  static const String verificationServer = 'http://localhost:5000';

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
        Uri.parse('$verificationServer/api/send-verification-code'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': email}),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          setState(() => _codeSent = true);
          _toast('Код отправлен на $email');
        } else {
          _toast(data['error'] ?? 'Ошибка отправки кода', isError: true);
        }
      } else {
        _toast('Не удалось отправить код. Проверьте сервер.',
            isError: true);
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
        Uri.parse('$verificationServer/api/verify-code'),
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

  String get _primaryButtonLabel {
    if (!_codeSent) return 'Отправить код';
    if (!_codeVerified) return 'Проверить код';
    return 'Создать аккаунт';
  }

  VoidCallback? get _primaryButtonOnPressed {
    if (_isLoading) return null;
    if (!_codeSent) return _sendVerificationCode;
    if (!_codeVerified) return _verifyCode;
    return _signUp;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Создать аккаунт',
                  style:
                      Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                ),
                const SizedBox(height: 6),
                Text(
                  _codeSent
                      ? (_codeVerified
                          ? 'Email подтверждён — придумайте пароль'
                          : 'Введите код из письма')
                      : 'Несколько шагов и вы в приложении',
                  style: TextStyle(
                      fontSize: 15,
                      color: scheme.onSurface.withOpacity(0.65)),
                ),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: 'Имя',
                    prefixIcon: Icon(Icons.person_outline,
                        color: scheme.onSurface.withOpacity(0.45)),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) return 'Введите имя';
                    if (value.length < 2) return 'Минимум 2 символа';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    hintText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined,
                        color: scheme.onSurface.withOpacity(0.45)),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Введите email';
                    }
                    if (!value.contains('@')) {
                      return 'Введите корректный email';
                    }
                    return null;
                  },
                ),
                if (_codeSent && !_codeVerified) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _verificationCodeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: InputDecoration(
                      hintText: 'Код из письма (6 цифр)',
                      prefixIcon: Icon(Icons.security_outlined,
                          color: scheme.onSurface.withOpacity(0.45)),
                      counterText: '',
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Введите код';
                      if (value.length != 6) return '6 цифр';
                      return null;
                    },
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _isLoading ? null : _sendVerificationCode,
                      child: const Text('Отправить код повторно'),
                    ),
                  ),
                ],
                if (_codeVerified) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: !_isPasswordVisible,
                    decoration: InputDecoration(
                      hintText: 'Пароль',
                      prefixIcon: Icon(Icons.lock_outline,
                          color: scheme.onSurface.withOpacity(0.45)),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _isPasswordVisible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: scheme.onSurface.withOpacity(0.45),
                        ),
                        onPressed: () => setState(
                            () => _isPasswordVisible = !_isPasswordVisible),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Введите пароль';
                      }
                      if (value.length < 6) return 'Минимум 6 символов';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: !_isConfirmPasswordVisible,
                    decoration: InputDecoration(
                      hintText: 'Повторите пароль',
                      prefixIcon: Icon(Icons.lock_outline,
                          color: scheme.onSurface.withOpacity(0.45)),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _isConfirmPasswordVisible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: scheme.onSurface.withOpacity(0.45),
                        ),
                        onPressed: () => setState(() =>
                            _isConfirmPasswordVisible =
                                !_isConfirmPasswordVisible),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Подтвердите пароль';
                      }
                      if (value != _passwordController.text) {
                        return 'Пароли не совпадают';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _primaryButtonOnPressed,
                  child: _isLoading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(_primaryButtonLabel),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Уже есть аккаунт? ',
                      style: TextStyle(
                          color: scheme.onSurface.withOpacity(0.65)),
                    ),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              Navigator.pushReplacement(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const LoginPage()),
                              );
                            },
                      child: const Text('Войти'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
