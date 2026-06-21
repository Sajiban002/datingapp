/// Уровни подписки приложения.
///
/// [free]  — бесплатный базовый доступ с ограничениями.
/// [plus]  — обычная платная подписка (дешевле): снимает базовые лимиты.
/// [pro]   — премиум-подписка (дороже): открывает всё, включая оформление
///           профиля, GIF и создание комнат.
enum SubscriptionTier { free, plus, pro }

extension SubscriptionTierX on SubscriptionTier {
  /// Машинное значение для Firestore.
  String get raw {
    switch (this) {
      case SubscriptionTier.free:
        return 'free';
      case SubscriptionTier.plus:
        return 'plus';
      case SubscriptionTier.pro:
        return 'pro';
    }
  }

  String get label {
    switch (this) {
      case SubscriptionTier.free:
        return 'Базовый';
      case SubscriptionTier.plus:
        return 'Plus';
      case SubscriptionTier.pro:
        return 'Pro';
    }
  }

  bool get isPaid => this != SubscriptionTier.free;

  /// Сравнение уровней: pro > plus > free.
  int get rank {
    switch (this) {
      case SubscriptionTier.free:
        return 0;
      case SubscriptionTier.plus:
        return 1;
      case SubscriptionTier.pro:
        return 2;
    }
  }

  bool atLeast(SubscriptionTier other) => rank >= other.rank;

  static SubscriptionTier fromRaw(String? raw) {
    switch (raw) {
      case 'plus':
        return SubscriptionTier.plus;
      case 'pro':
        return SubscriptionTier.pro;
      default:
        return SubscriptionTier.free;
    }
  }
}

/// Набор прав, которые даёт уровень подписки. Единый источник правды:
/// все ограничения по всему приложению считаются отсюда.
class Entitlements {
  const Entitlements._({
    required this.tier,
    required this.maxFriends,
    required this.maxAlbumPhotos,
    required this.canUseUniqueUsername,
    required this.canCustomizeProfile,
    required this.canCustomizeAlbumGrid,
    required this.canUseGifs,
    required this.canCreateRooms,
  });

  final SubscriptionTier tier;

  /// Максимум друзей. -1 = без ограничения.
  final int maxFriends;

  /// Максимум фото в альбоме.
  final int maxAlbumPhotos;

  /// Можно ли занять уникальный @username.
  final bool canUseUniqueUsername;

  /// Кастомная шапка профиля + кастомные стикеры.
  final bool canCustomizeProfile;

  /// Сетка-конструктор фотоальбома: объединение ячеек в крупные плитки
  /// (2×2, 3×3 и т.д.) и свободная перестановка фото. Платная возможность —
  /// открывается с уровня Plus.
  final bool canCustomizeAlbumGrid;

  /// Вставка GIF в фото/альбом.
  final bool canUseGifs;

  /// Создание чат-комнат.
  final bool canCreateRooms;

  bool get unlimitedFriends => maxFriends < 0;

  // Базовый уровень: альбом из 12 фото, но только обычная сетка 1×1 —
  // конструктор крупных плиток недоступен.
  static const Entitlements free = Entitlements._(
    tier: SubscriptionTier.free,
    maxFriends: 5,
    maxAlbumPhotos: 12,
    canUseUniqueUsername: false,
    canCustomizeProfile: false,
    canCustomizeAlbumGrid: false,
    canUseGifs: false,
    canCreateRooms: false,
  );

  // Plus (обычная платная): те же 12 фото, но открывается сетка-конструктор —
  // можно объединять ячейки в крупные плитки (2×2, 3×3) и свободно
  // переставлять фотографии.
  static const Entitlements plus = Entitlements._(
    tier: SubscriptionTier.plus,
    maxFriends: 50,
    maxAlbumPhotos: 12,
    canUseUniqueUsername: true,
    canCustomizeProfile: false,
    canCustomizeAlbumGrid: true,
    canUseGifs: false,
    canCreateRooms: false,
  );

  // Pro (премиум): расширенный альбом до 24 фото, сетка-конструктор и
  // поддержка анимированных GIF, плюс оформление профиля и комнаты.
  static const Entitlements pro = Entitlements._(
    tier: SubscriptionTier.pro,
    maxFriends: -1,
    maxAlbumPhotos: 24,
    canUseUniqueUsername: true,
    canCustomizeProfile: true,
    canCustomizeAlbumGrid: true,
    canUseGifs: true,
    canCreateRooms: true,
  );

  static Entitlements of(SubscriptionTier tier) {
    switch (tier) {
      case SubscriptionTier.free:
        return free;
      case SubscriptionTier.plus:
        return plus;
      case SubscriptionTier.pro:
        return pro;
    }
  }
}

/// Привязанная карта в маскированном виде. Полный номер/CVC никогда не
/// хранятся — только бренд, последние 4 цифры и срок действия для показа.
class PaymentCard {
  const PaymentCard({
    required this.brand,
    required this.last4,
    this.expMonth,
    this.expYear,
  });

  final String brand; // 'Visa' | 'Mastercard' | 'МИР' | 'Карта'
  final String last4;
  final int? expMonth;
  final int? expYear;

  String get masked => '•••• $last4';

  String? get expLabel {
    if (expMonth == null || expYear == null) return null;
    final mm = expMonth!.toString().padLeft(2, '0');
    final yy = (expYear! % 100).toString().padLeft(2, '0');
    return '$mm/$yy';
  }

  Map<String, dynamic> toMap() => {
        'brand': brand,
        'last4': last4,
        if (expMonth != null) 'expMonth': expMonth,
        if (expYear != null) 'expYear': expYear,
      };

  static PaymentCard? fromMap(Map<String, dynamic>? m) {
    if (m == null) return null;
    final last4 = (m['last4'] as String?)?.trim() ?? '';
    if (last4.isEmpty) return null;
    return PaymentCard(
      brand: (m['brand'] as String?)?.trim().isNotEmpty == true
          ? m['brand'] as String
          : 'Карта',
      last4: last4,
      expMonth: (m['expMonth'] as num?)?.toInt(),
      expYear: (m['expYear'] as num?)?.toInt(),
    );
  }

  /// Определяет платёжную систему по первым цифрам номера карты.
  static String brandFromNumber(String digits) {
    final d = digits.replaceAll(RegExp(r'\s'), '');
    if (d.isEmpty) return 'Карта';
    if (d.startsWith('4')) return 'Visa';
    final two = d.length >= 2 ? int.tryParse(d.substring(0, 2)) ?? 0 : 0;
    final four = d.length >= 4 ? int.tryParse(d.substring(0, 4)) ?? 0 : 0;
    if (two == 34 || two == 37) return 'American Express';
    // МИР (2200–2204) проверяем до диапазона Mastercard, иначе попадает в него.
    if (four >= 2200 && four <= 2204) return 'МИР';
    if (two >= 51 && two <= 55) return 'Mastercard';
    // Mastercard 2-series — 2221–2720 (не пересекается с МИР).
    if (four >= 2221 && four <= 2720) return 'Mastercard';
    if (d.startsWith('6')) return 'Discover';
    return 'Карта';
  }
}

/// Описание тарифа для экрана подписки (paywall).
class SubscriptionPlan {
  const SubscriptionPlan({
    required this.tier,
    required this.title,
    required this.tagline,
    required this.monthlyPrice,
    required this.yearlyPrice,
    required this.perks,
  });

  final SubscriptionTier tier;
  final String title;
  final String tagline;

  /// Цена в тенге (KZT) за месяц / за год.
  final int monthlyPrice;
  final int yearlyPrice;

  /// Список преимуществ для отображения.
  final List<String> perks;

  static const List<SubscriptionPlan> catalog = [
    SubscriptionPlan(
      tier: SubscriptionTier.plus,
      title: 'Plus',
      tagline: 'Больше возможностей каждый день',
      monthlyPrice: 799,
      yearlyPrice: 7990,
      perks: [
        'Сетка-конструктор альбома: крупные плитки 2×2 и 3×3',
        'Свободная перестановка фото в альбоме',
        'До 12 фото в альбоме',
        'До 50 друзей',
        'Уникальный @username',
        'Без рекламы',
      ],
    ),
    SubscriptionPlan(
      tier: SubscriptionTier.pro,
      title: 'Pro',
      tagline: 'Полный доступ ко всему',
      monthlyPrice: 1299,
      yearlyPrice: 12990,
      perks: [
        'Расширенный альбом — до 24 фото',
        'Анимированные GIF в альбоме',
        'Сетка-конструктор: плитки 2×2, 3×3 и перестановка',
        'Безлимит друзей и уникальный @username',
        'Оформление профиля: шапка и стикеры',
        'Создание чат-комнат',
      ],
    ),
  ];
}
