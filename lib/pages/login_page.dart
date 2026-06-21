import 'package:dating_app/pages/signup_page.dart';
import 'package:dating_app/pages/forgot_password_page.dart';
import 'package:dating_app/services/device_service.dart';
import 'package:dating_app/services/login_throttle.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/app_button.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

// Единый бренд-акцент из темы — без дублирования hex-значений по страницам.
const _kPrimary = AppColors.brand;

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _showForgotHint = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();

    // Проверяем активную блокировку до обращения к серверу.
    final locked = LoginThrottle.instance.lockRemaining(email);
    if (locked != null) {
      _showError(
          'Слишком много попыток. Попробуйте через ${LoginThrottle.humanize(locked)}.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: _passwordController.text.trim(),
      );
      if (mounted && cred.user != null) {
        LoginThrottle.instance.registerSuccess(email);
        DeviceService.instance.checkAndRecord(); // уведомление о новом устройстве
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final isPasswordError = e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'user-not-found';
      if (isPasswordError) {
        final res = LoginThrottle.instance.registerFailure(email);
        setState(() => _showForgotHint =
            res.showForgotHint || LoginThrottle.instance.shouldShowForgotHint(email));
        if (res.locked) {
          _showError(
              'Слишком много попыток. Вход заблокирован на ${LoginThrottle.humanize(res.lockDuration!)}.');
          return;
        }
      }
      String message;
      switch (e.code) {
        case 'user-not-found':
          message = 'Пользователь с таким email не найден';
          break;
        case 'wrong-password':
          message = 'Неверный пароль';
          break;
        case 'invalid-email':
          message = 'Некорректный email';
          break;
        case 'invalid-credential':
          message = 'Неверный email или пароль';
          break;
        default:
          message = e.message ?? 'Не удалось войти';
      }
      _showError(message);
    } catch (_) {
      if (!mounted) return;
      _showError('Неизвестная ошибка. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
                  _BrandMark(color: _kPrimary),
                  const SizedBox(height: 28),
                  Text(
                    'С возвращением',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Войдите, чтобы продолжить',
                    style: TextStyle(
                      fontSize: 15,
                      color: scheme.onSurface.withOpacity(0.5),
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: _dec('Email', Icons.mail_outline_rounded),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Введите email';
                      if (!v.contains('@')) return 'Введите корректный email';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: !_isPasswordVisible,
                    autofillHints: const [AutofillHints.password],
                    decoration: _dec('Пароль', Icons.lock_outline_rounded)
                        .copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          _isPasswordVisible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: scheme.onSurface.withOpacity(0.4),
                          size: 20,
                        ),
                        onPressed: () => setState(
                            () => _isPasswordVisible = !_isPasswordVisible),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Введите пароль';
                      if (v.length < 6) return 'Минимум 6 символов';
                      return null;
                    },
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ForgotPasswordPage(
                              initialEmail: _emailController.text.trim(),
                            ),
                          ),
                        );
                      },
                      style: TextButton.styleFrom(foregroundColor: _kPrimary),
                      child: const Text('Забыли пароль?',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500)),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: _showForgotHint
                        ? Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _kPrimary.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline_rounded,
                                    size: 18, color: _kPrimary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Не помните пароль? Можно сменить его.',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: scheme.onSurface
                                            .withOpacity(0.75)),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => ForgotPasswordPage(
                                            initialEmail:
                                                _emailController.text.trim())),
                                  ),
                                  style: TextButton.styleFrom(
                                      foregroundColor: _kPrimary,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6)),
                                  child: const Text('Сменить',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: 'Войти',
                    onPressed: _signIn,
                    loading: _isLoading,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Нет аккаунта?',
                          style: TextStyle(
                              color: scheme.onSurface.withOpacity(0.5),
                              fontSize: 14)),
                      TextButton(
                        onPressed: () => Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (_) => const SignupPage()),
                        ),
                        style: TextButton.styleFrom(foregroundColor: _kPrimary),
                        child: const Text('Создать',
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

  InputDecoration _dec(String hint, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
          color: scheme.onSurface.withOpacity(0.4), fontSize: 15),
      prefixIcon:
          Icon(icon, color: scheme.onSurface.withOpacity(0.4), size: 20),
      filled: true,
      fillColor: scheme.onSurface.withOpacity(0.04),
      border: border(Colors.transparent, 0),
      enabledBorder: border(Colors.transparent, 0),
      focusedBorder: border(_kPrimary, 1.5),
      errorBorder: border(AppColors.error, 1),
      focusedErrorBorder: border(AppColors.error, 1.5),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }
}

/// Минималистичный знак бренда: мягкий круг с иконкой.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(Icons.local_fire_department_rounded,
            color: color, size: 30),
      ),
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
