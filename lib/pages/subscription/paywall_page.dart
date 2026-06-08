import 'package:dating_app/models/currency.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/subscription/checkout_page.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/pages/verification_page.dart';

/// Премиальный онбординг подписки.
///
/// Три «страницы» — по одной на каждую версию (Базовый, Plus, Pro) — со своим
/// настроением, градиентом и плюшками. Свайпается как карусель; открывается на
/// странице [highlight], если задано (например, когда упёрлись в лимит функции).
class PaywallPage extends StatefulWidget {
  const PaywallPage({super.key, this.highlight});

  final SubscriptionTier? highlight;

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends State<PaywallPage> {
  late final PageController _controller;
  final FirestoreService _firestoreService = FirestoreService();

  bool _yearly = true;
  AppCurrency _currency = AppCurrency.kzt;
  UserModel? _giftTo;

  late final List<_TierVisual> _tiers = _buildTiers();
  late int _index = _initialIndex();

  int _initialIndex() {
    final h = widget.highlight;
    if (h == null) return 2; // по умолчанию показываем Pro
    final i = _tiers.indexWhere((t) => t.tier == h);
    return i < 0 ? 2 : i;
  }

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: _index, viewportFraction: 0.88);
    _controller.addListener(() {
      final p = _controller.page?.round() ?? _index;
      if (p != _index) setState(() => _index = p);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _tiers[_index];
    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              active.bgTop,
              const Color(0xFF0E0E14),
              const Color(0xFF08080C),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _topBar(),
              const SizedBox(height: 6),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _tiers.length,
                  padEnds: true,
                  itemBuilder: (context, i) {
                    return AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        double page = _index.toDouble();
                        if (_controller.hasClients &&
                            _controller.position.haveDimensions) {
                          page = _controller.page ?? page;
                        }
                        final delta = (page - i);
                        final scale =
                            (1 - delta.abs() * 0.14).clamp(0.86, 1.0);
                        final opacity =
                            (1 - delta.abs() * 0.5).clamp(0.4, 1.0);
                        return Center(
                          child: Transform.scale(
                            scale: scale,
                            child: Opacity(opacity: opacity, child: child),
                          ),
                        );
                      },
                      child: _TierCard(
                        visual: _tiers[i],
                        yearly: _yearly,
                        currency: _currency,
                        gifting: _giftTo != null,
                        onSelect: () => _onSelect(_tiers[i]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              _Dots(count: _tiers.length, index: _index),
              const SizedBox(height: 10),
              _giftRow(),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          const Spacer(),
          _GlassBillingToggle(
            yearly: _yearly,
            onChanged: (v) => setState(() => _yearly = v),
          ),
          const SizedBox(width: 8),
          _GlassCurrencyPicker(
            value: _currency,
            onChanged: (c) => setState(() => _currency = c),
          ),
        ],
      ),
    );
  }

  Widget _giftRow() {
    if (_giftTo != null) {
      final u = _giftTo!;
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.10),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withOpacity(0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.card_giftcard_rounded,
                  color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(
                'Подарок для ${u.name ?? 'друга'}',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded,
                    color: Colors.white70, size: 18),
                onPressed: () => setState(() => _giftTo = null),
              ),
            ],
          ),
        ),
      );
    }
    return TextButton.icon(
      onPressed: _pickFriend,
      icon: const Icon(Icons.card_giftcard_rounded,
          color: Colors.white70, size: 18),
      label: const Text('Подарить другу',
          style: TextStyle(color: Colors.white70)),
    );
  }

  // ── Действия ───────────────────────────────────────────────────────────────
  Future<void> _onSelect(_TierVisual v) async {
    if (v.tier == SubscriptionTier.free) {
      Navigator.pop(context);
      return;
    }
    final plan = SubscriptionPlan.catalog.firstWhere((p) => p.tier == v.tier);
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
    if (ok == true && mounted) Navigator.pop(context, true);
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
    if (friend != null && mounted) setState(() => _giftTo = friend);
  }

  List<_TierVisual> _buildTiers() {
    final plus = SubscriptionPlan.catalog
        .firstWhere((p) => p.tier == SubscriptionTier.plus);
    final pro = SubscriptionPlan.catalog
        .firstWhere((p) => p.tier == SubscriptionTier.pro);
    return [
      const _TierVisual(
        tier: SubscriptionTier.free,
        title: 'Базовый',
        tagline: 'С чего начинается Spark',
        monthly: 0,
        yearly: 0,
        perks: [
          'Знакомства и переписки',
          'До 5 друзей',
          'До 12 фото в альбоме (обычная сетка)',
          'Базовый профиль',
        ],
        emblem: Icons.local_fire_department_rounded,
        accent: Color(0xFF4ECDC4),
        bgTop: Color(0xFF14323A),
        cardTop: Color(0xFF1C3A42),
        cardBottom: Color(0xFF11252B),
      ),
      _TierVisual(
        tier: SubscriptionTier.plus,
        title: plus.title,
        tagline: plus.tagline,
        monthly: plus.monthlyPrice,
        yearly: plus.yearlyPrice,
        perks: plus.perks,
        emblem: Icons.bolt_rounded,
        accent: const Color(0xFF7C9CFF),
        bgTop: const Color(0xFF2A2350),
        cardTop: const Color(0xFF4B3FA8),
        cardBottom: const Color(0xFF2A2A6E),
      ),
      _TierVisual(
        tier: SubscriptionTier.pro,
        title: pro.title,
        tagline: pro.tagline,
        monthly: pro.monthlyPrice,
        yearly: pro.yearlyPrice,
        perks: pro.perks,
        emblem: Icons.workspace_premium_rounded,
        accent: const Color(0xFFFFD27D),
        bgTop: const Color(0xFF3A1E2A),
        cardTop: const Color(0xFF7A3B5B),
        cardBottom: const Color(0xFF3A1E2E),
      ),
    ];
  }
}

/// Визуальное описание тарифа для онбординга.
class _TierVisual {
  const _TierVisual({
    required this.tier,
    required this.title,
    required this.tagline,
    required this.monthly,
    required this.yearly,
    required this.perks,
    required this.emblem,
    required this.accent,
    required this.bgTop,
    required this.cardTop,
    required this.cardBottom,
  });

  final SubscriptionTier tier;
  final String title;
  final String tagline;
  final int monthly;
  final int yearly;
  final List<String> perks;
  final IconData emblem;
  final Color accent;
  final Color bgTop;
  final Color cardTop;
  final Color cardBottom;

  bool get isFree => tier == SubscriptionTier.free;
}

/// Карточка одного тарифа на всю высоту страницы карусели.
class _TierCard extends StatelessWidget {
  const _TierCard({
    required this.visual,
    required this.yearly,
    required this.currency,
    required this.gifting,
    required this.onSelect,
  });

  final _TierVisual visual;
  final bool yearly;
  final AppCurrency currency;
  final bool gifting;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final price = yearly ? visual.yearly : visual.monthly;
    final period = yearly ? 'год' : 'мес';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [visual.cardTop, visual.cardBottom],
          ),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withOpacity(0.12)),
          boxShadow: [
            BoxShadow(
              color: visual.accent.withOpacity(0.22),
              blurRadius: 40,
              spreadRadius: -6,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Мягкое свечение в углу — «необычность» без перегруза.
            Positioned(
              top: -40,
              right: -30,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    visual.accent.withOpacity(0.45),
                    visual.accent.withOpacity(0.0),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _emblem(),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text(
                        visual.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (!visual.isFree)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: visual.accent.withOpacity(0.22),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            visual.tier == SubscriptionTier.pro
                                ? 'Всё включено'
                                : 'Популярно',
                            style: TextStyle(
                              color: visual.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    visual.tagline,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _priceLine(price, period),
                  const SizedBox(height: 18),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      physics: const BouncingScrollPhysics(),
                      children: [
                        for (final perk in visual.perks) _perkRow(perk),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _cta(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emblem() {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: Icon(visual.emblem, color: visual.accent, size: 30),
    );
  }

  Widget _priceLine(int price, String period) {
    if (visual.isFree) {
      return Text(
        'Бесплатно',
        style: TextStyle(
          color: Colors.white.withOpacity(0.92),
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          currency.format(price),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '/ $period',
          style: TextStyle(
            color: Colors.white.withOpacity(0.6),
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _perkRow(String perk) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: visual.accent.withOpacity(0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 14, color: visual.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              perk,
              style: TextStyle(
                color: Colors.white.withOpacity(0.92),
                fontSize: 14.5,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cta(BuildContext context) {
    final label = visual.isFree
        ? 'Продолжить бесплатно'
        : (gifting ? 'Подарить ${visual.title}' : 'Оформить ${visual.title}');
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: visual.isFree
          ? OutlinedButton(
              onPressed: onSelect,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withOpacity(0.35)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            )
          : ElevatedButton(
              onPressed: onSelect,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: visual.cardBottom,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)),
            ),
    );
  }
}

/// Точки-индикатор страниц.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == index ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(i == index ? 0.95 : 0.35),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

/// Стеклянный переключатель месяц/год для тёмного фона.
class _GlassBillingToggle extends StatelessWidget {
  const _GlassBillingToggle({required this.yearly, required this.onChanged});
  final bool yearly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _seg('Месяц', !yearly, () => onChanged(false)),
          _seg('Год', yearly, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _seg(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: active ? const Color(0xFF15151B) : Colors.white70,
          ),
        ),
      ),
    );
  }
}

/// Стеклянный выбор валюты для тёмного фона.
class _GlassCurrencyPicker extends StatelessWidget {
  const _GlassCurrencyPicker({required this.value, required this.onChanged});
  final AppCurrency value;
  final ValueChanged<AppCurrency> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<AppCurrency>(
      initialValue: value,
      onSelected: onChanged,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      itemBuilder: (_) => [
        for (final c in [AppCurrency.usd, AppCurrency.kzt, AppCurrency.rub])
          PopupMenuItem(value: c, child: Text('${c.code}  ${c.symbol}')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value.code,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded,
                size: 18, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

/// Аватар получателя подарка с защитой от битой ссылки.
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
