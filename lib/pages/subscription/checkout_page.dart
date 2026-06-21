import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/currency.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Экран оплаты картой.
///
/// Полноценная форма с вводом и валидацией данных карты (номер по алгоритму
/// Луна, срок, CVC, имя), согласием с условиями и подтверждением. После
/// успешного подтверждения активирует выбранный тариф.
class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.plan,
    required this.yearly,
    this.currency = AppCurrency.rub,
    this.recipient,
  });

  final SubscriptionPlan plan;
  final bool yearly;
  final AppCurrency currency;

  /// Если задан — подписка дарится этому другу, а не покупается себе.
  final UserModel? recipient;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _formKey = GlobalKey<FormState>();
  final _numberController = TextEditingController();
  final _expiryController = TextEditingController();
  final _cvcController = TextEditingController();
  final _nameController = TextEditingController();

  bool _agreed = false;
  bool _processing = false;
  String _brand = '';

  int get _price =>
      widget.yearly ? widget.plan.yearlyPrice : widget.plan.monthlyPrice;
  int get _months => widget.yearly ? 12 : 1;

  @override
  void dispose() {
    _numberController.dispose();
    _expiryController.dispose();
    _cvcController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Оплата'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            24,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _OrderSummary(
                  title: widget.plan.title,
                  period: widget.yearly ? 'на год' : 'на месяц',
                  priceLabel: widget.currency.format(_price),
                  recipient: widget.recipient,
                ),
                const SizedBox(height: 24),
                Text(
                  'Данные карты',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _numberController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(19),
                    _CardNumberFormatter(),
                  ],
                  onChanged: (v) {
                    final b = PaymentCard.brandFromNumber(v);
                    final shown = b == 'Карта' ? '' : b;
                    if (shown != _brand) setState(() => _brand = shown);
                  },
                  decoration: InputDecoration(
                    hintText: '0000 0000 0000 0000',
                    prefixIcon:
                        const Icon(Icons.credit_card_rounded, size: 20),
                    suffixIcon: _brand.isEmpty
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Align(
                              alignment: Alignment.centerRight,
                              widthFactor: 1,
                              child: Text(
                                _brand,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                  ),
                  validator: _validateNumber,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _expiryController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                          _ExpiryFormatter(),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'ММ/ГГ',
                          prefixIcon: Icon(Icons.event_rounded, size: 20),
                        ),
                        validator: _validateExpiry,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _cvcController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'CVC',
                          prefixIcon: Icon(Icons.lock_outline, size: 20),
                        ),
                        validator: (v) {
                          if (v == null || v.length < 3) return 'CVC';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    hintText: 'Имя на карте',
                    prefixIcon: Icon(Icons.person_outline, size: 20),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 2) {
                      return 'Введите имя как на карте';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _TermsCheckbox(
                  value: _agreed,
                  onChanged: (v) => setState(() => _agreed = v),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: (_agreed && !_processing) ? _pay : null,
                    child: _processing
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(widget.recipient != null
                            ? 'Подарить · ${widget.currency.format(_price)}'
                            : 'Оплатить ${widget.currency.format(_price)}'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_rounded,
                        size: 14, color: scheme.onSurface.withOpacity(0.4)),
                    const SizedBox(width: 6),
                    Text(
                      'Данные передаются по защищённому соединению',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurface.withOpacity(0.45),
                      ),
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

  String? _validateNumber(String? v) {
    final digits = (v ?? '').replaceAll(' ', '');
    if (digits.isEmpty) return 'Введите номер карты';
    // Длина зависит от платёжной системы: American Express — 15 цифр,
    // остальные — от 13 до 19 (стандарт ISO/IEC 7812).
    final isAmex = digits.startsWith('34') || digits.startsWith('37');
    final minLen = isAmex ? 15 : 13;
    if (digits.length < minLen) return 'Введите номер карты полностью';
    if (!_luhnValid(digits)) return 'Неверный номер карты';
    return null;
  }

  String? _validateExpiry(String? v) {
    final s = v ?? '';
    if (s.length != 5) return 'ММ/ГГ';
    final mm = int.tryParse(s.substring(0, 2));
    final yy = int.tryParse(s.substring(3, 5));
    if (mm == null || yy == null || mm < 1 || mm > 12) {
      return 'Неверный срок';
    }
    final now = DateTime.now();
    final expYear = 2000 + yy;
    final exp = DateTime(expYear, mm + 1, 0);
    if (exp.isBefore(DateTime(now.year, now.month, 1))) {
      return 'Карта истекла';
    }
    return null;
  }

  static bool _luhnValid(String digits) {
    int sum = 0;
    bool alt = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var n = int.parse(digits[i]);
      if (alt) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      alt = !alt;
    }
    return sum % 10 == 0;
  }

  Future<void> _pay() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agreed) return;

    setState(() => _processing = true);
    try {
      // Имитация обращения к платёжному провайдеру.
      await Future.delayed(const Duration(milliseconds: 1200));
      final recipient = widget.recipient;
      await SubscriptionService.instance.activate(
        tier: widget.plan.tier,
        months: _months,
        uid: recipient?.uid, // null → активируем себе
      );

      // Сохраняем маскированную карту покупателя (для показа в настройках).
      // Полный номер/CVC не хранится — только бренд, последние 4 и срок.
      await SubscriptionService.instance.saveCard(_buildMaskedCard());
      // Уведомляем друга о подарке.
      if (recipient != null) {
        try {
          await FirebaseFirestore.instance.collection('notifications').add({
            'userId': recipient.uid,
            'kind': 'gift_subscription',
            'title': 'Вам подарили ${widget.plan.title}!',
            'body': 'Друг подарил вам подписку ${widget.plan.title} '
                '${widget.yearly ? 'на год' : 'на месяц'}. Наслаждайтесь!',
            'read': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
      }
      if (!mounted) return;
      await _showSuccess();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _processing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось оформить подписку: $e')),
      );
    }
  }

  PaymentCard _buildMaskedCard() {
    final digits = _numberController.text.replaceAll(' ', '');
    final last4 =
        digits.length >= 4 ? digits.substring(digits.length - 4) : digits;
    final brand = PaymentCard.brandFromNumber(digits);
    int? em;
    int? ey;
    final exp = _expiryController.text.split('/');
    if (exp.length == 2) {
      em = int.tryParse(exp[0]);
      final yy = int.tryParse(exp[1]);
      if (yy != null) ey = 2000 + yy;
    }
    return PaymentCard(
      brand: brand,
      last4: last4,
      expMonth: em,
      expYear: ey,
    );
  }

  Future<void> _showSuccess() {
    final scheme = Theme.of(context).colorScheme;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded,
                  color: scheme.primary, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              widget.recipient != null
                  ? 'Подарок отправлен'
                  : '${widget.plan.title} активирован',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.recipient != null
                  ? '${widget.recipient!.name ?? 'Друг'} получит ${widget.plan.title}.'
                  : 'Все возможности уже доступны.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: scheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отлично'),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({
    required this.title,
    required this.period,
    required this.priceLabel,
    this.recipient,
  });
  final String title;
  final String period;
  final String priceLabel;
  final UserModel? recipient;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.workspace_premium_rounded,
                color: scheme.primary, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipient != null
                      ? 'Подарок · ${recipient!.name ?? 'другу'}'
                      : 'Подписка $title',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  recipient != null ? '$title · $period' : period,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          Text(
            priceLabel,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: scheme.primary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 11),
                child: Text(
                  'Я принимаю условия подписки и согласен с правилами '
                  'и политикой конфиденциальности.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: scheme.onSurface.withOpacity(0.7),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Группирует номер карты по 4 цифры: «1234 5678 9012 3456».
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(' ', '');
    // American Express группируется 4-6-5, остальные карты — по 4 цифры.
    final isAmex = digits.startsWith('34') || digits.startsWith('37');
    final groups = isAmex ? const [4, 6, 5] : const [4, 4, 4, 4, 3];
    final buf = StringBuffer();
    var idx = 0;
    for (var g = 0; g < groups.length && idx < digits.length; g++) {
      if (g != 0) buf.write(' ');
      final end = (idx + groups[g]) > digits.length
          ? digits.length
          : idx + groups[g];
      buf.write(digits.substring(idx, end));
      idx = end;
    }
    if (idx < digits.length) buf.write(digits.substring(idx));
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Форматирует срок действия в «ММ/ГГ».
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll('/', '');
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2) buf.write('/');
      buf.write(digits[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
