import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/pages/subscription/checkout_page.dart';
import 'package:flutter/material.dart';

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
            const SizedBox(height: 20),
            for (final plan in SubscriptionPlan.catalog) ...[
              _PlanCard(
                plan: plan,
                yearly: _yearly,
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
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckoutPage(plan: plan, yearly: _yearly),
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(context, true);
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
    required this.highlighted,
    required this.onSelect,
  });

  final SubscriptionPlan plan;
  final bool yearly;
  final bool highlighted;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final price = yearly ? plan.yearlyPrice : plan.monthlyPrice;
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
                '$price ₽',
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
                    child: Text('Выбрать ${plan.title}'),
                  )
                : OutlinedButton(
                    onPressed: onSelect,
                    child: Text('Выбрать ${plan.title}'),
                  ),
          ),
        ],
      ),
    );
  }
}
