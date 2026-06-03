import 'package:dating_app/models/currency.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/subscription/checkout_page.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/pages/verification_page.dart';

/// Экран выбора тарифа (paywall).
///
/// Показывает Plus и Pro с ценами за месяц/год и списком возможностей.
/// [highlight] — какой тариф подсветить (например, когда пользователь упёрся
/// в ограничение конкретной функции).
class PaywallPage extends StatefulWidget {
  const PaywallPage({super.key, this.highlight});

  final SubscriptionTier? highlight;

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends State<PaywallPage> {
  bool _yearly = true;
  AppCurrency _currency = AppCurrency.kzt;
  final FirestoreService _firestoreService = FirestoreService();

  /// Кому дарим подписку (null — покупаем себе).
  UserModel? _giftTo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          _CurrencyPicker(
            value: _currency,
            onChanged: (c) => setState(() => _currency = c),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: scheme.primary.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(Icons.workspace_premium_rounded,
                    color: scheme.primary, size: 34),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Откройте больше',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Подписка снимает ограничения и открывает оформление профиля.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface.withOpacity(0.6),
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            _BillingToggle(
              yearly: _yearly,
              onChanged: (v) => setState(() => _yearly = v),
            ),
            const SizedBox(height: 16),
            _GiftBanner(
              recipient: _giftTo,
              onPick: _pickFriend,
              onClear: () => setState(() => _giftTo = null),
            ),
            const SizedBox(height: 16),
            for (final plan in SubscriptionPlan.catalog) ...[
              _PlanCard(
                plan: plan,
                yearly: _yearly,
                currency: _currency,
                gifting: _giftTo != null,
                highlighted: widget.highlight == plan.tier ||
                    (widget.highlight == null &&
                        plan.tier == SubscriptionTier.pro),
                onSelect: () => _select(plan),
              ),
              const SizedBox(height: 16),
            ],
            const SizedBox(height: 8),
            Text(
              'Оплата спишется после подтверждения. Отменить можно в любой момент.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface.withOpacity(0.45),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _select(SubscriptionPlan plan) async {
    // Подписку можно оформить только после верификации личности.
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final me = await _firestoreService.getUserProfile(uid);
    if (!mounted) return;
    if (me == null || !me.hasVerificationBadge) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Нужна верификация'),
          content: const Text(
            'Оформить подписку могут только проверенные пользователи. '
            'Пройдите верификацию личности — это займёт пару минут.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Позже'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Пройти верификацию'),
            ),
          ],
        ),
      );
      if (go == true && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const VerificationPage()),
        );
      }
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckoutPage(
          plan: plan,
          yearly: _yearly,
          currency: _currency,
          recipient: _giftTo,
        ),
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _pickFriend() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return;
    final friend = await showModalBottomSheet<UserModel>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FriendPickerSheet(myUid: myUid),
    );
    if (friend != null && mounted) {
      setState(() => _giftTo = friend);
    }
  }
}

class _BillingToggle extends StatelessWidget {
  const _BillingToggle({required this.yearly, required this.onChanged});
  final bool yearly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _seg(context, 'Месяц', !yearly, () => onChanged(false)),
          _seg(context, 'Год · выгоднее', yearly, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _seg(
      BuildContext context, String label, bool active, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? scheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: active
                  ? scheme.onSurface
                  : scheme.onSurface.withOpacity(0.5),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.yearly,
    required this.currency,
    required this.gifting,
    required this.highlighted,
    required this.onSelect,
  });

  final SubscriptionPlan plan;
  final bool yearly;
  final AppCurrency currency;
  final bool gifting;
  final bool highlighted;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final priceRub = yearly ? plan.yearlyPrice : plan.monthlyPrice;
    final period = yearly ? 'год' : 'мес';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted
              ? scheme.primary
              : scheme.onSurface.withOpacity(0.10),
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                plan.title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              if (highlighted)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: scheme.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Популярно',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            plan.tagline,
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurface.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                currency.format(priceRub),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '/ $period',
                style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withOpacity(0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final perk in plan.perks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_rounded,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      perk,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        color: scheme.onSurface.withOpacity(0.85),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            width: double.infinity,
            child: highlighted
                ? ElevatedButton(
                    onPressed: onSelect,
                    child: Text(gifting
                        ? 'Подарить ${plan.title}'
                        : 'Выбрать ${plan.title}'),
                  )
                : OutlinedButton(
                    onPressed: onSelect,
                    child: Text(gifting
                        ? 'Подарить ${plan.title}'
                        : 'Выбрать ${plan.title}'),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Переключатель валюты в правом верхнем углу (USD / KZT / RUB).
class _CurrencyPicker extends StatelessWidget {
  const _CurrencyPicker({required this.value, required this.onChanged});
  final AppCurrency value;
  final ValueChanged<AppCurrency> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<AppCurrency>(
      initialValue: value,
      onSelected: onChanged,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      itemBuilder: (_) => [
        for (final c in [AppCurrency.usd, AppCurrency.kzt, AppCurrency.rub])
          PopupMenuItem(
            value: c,
            child: Text('${c.code}  ${c.symbol}'),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.onSurface.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value.code,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded,
                size: 18, color: scheme.onSurface.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }
}

/// Баннер дарения: кнопка «Подарить другу» или карточка выбранного получателя.
class _GiftBanner extends StatelessWidget {
  const _GiftBanner({
    required this.recipient,
    required this.onPick,
    required this.onClear,
  });

  final UserModel? recipient;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (recipient == null) {
      return OutlinedButton.icon(
        onPressed: onPick,
        icon: const Icon(Icons.card_giftcard_rounded, size: 20),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.onSurface.withOpacity(0.15)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        label: const Text('Подарить другу'),
      );
    }
    final u = recipient!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.card_giftcard_rounded, color: scheme.primary, size: 20),
          const SizedBox(width: 10),
          _GiftAvatar(url: u.avatarUrl, scheme: scheme, radius: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Подарок для',
                    style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurface.withOpacity(0.55))),
                Text(u.name ?? 'Друг',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

/// Аватар с защитой от битой ссылки (не показывает «сломанную картинку»).
class _GiftAvatar extends StatelessWidget {
  const _GiftAvatar(
      {required this.url, required this.scheme, required this.radius});
  final String? url;
  final ColorScheme scheme;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(Icons.person, size: radius, color: scheme.onSurface),
    );
    if (url == null || url!.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (_, child, p) => p == null ? child : fallback,
        ),
      ),
    );
  }
}

/// Нижний лист со списком друзей для выбора получателя подарка.
class _FriendPickerSheet extends StatelessWidget {
  const _FriendPickerSheet({required this.myUid});
  final String myUid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final friends = FriendsService();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text('Кому подарить?',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface)),
            const SizedBox(height: 8),
            Flexible(
              child: StreamBuilder<List<String>>(
                stream: friends.watchFriendUids(myUid),
                builder: (context, snap) {
                  final uids = snap.data ?? const [];
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(),
                    );
                  }
                  if (uids.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text('У вас пока нет друзей для подарка',
                          style: TextStyle(
                              color: scheme.onSurface.withOpacity(0.5))),
                    );
                  }
                  return FutureBuilder<List<UserModel>>(
                    future: friends.fetchFriends(uids),
                    builder: (context, fs) {
                      final list = fs.data ?? const [];
                      if (fs.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: CircularProgressIndicator(),
                        );
                      }
                      return ListView.builder(
                        shrinkWrap: true,
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final u = list[i];
                          return ListTile(
                            leading: _GiftAvatar(
                                url: u.avatarUrl, scheme: scheme, radius: 20),
                            title: Text(u.name ?? 'Без имени'),
                            subtitle: (u.username ?? '').isNotEmpty
                                ? Text('@${u.username!}')
                                : null,
                            onTap: () => Navigator.pop(context, u),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
