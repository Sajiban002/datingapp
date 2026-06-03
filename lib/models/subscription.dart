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

  /// Вставка GIF в фото/альбом.
  final bool canUseGifs;

  /// Создание чат-комнат.
  final bool canCreateRooms;

  bool get unlimitedFriends => maxFriends < 0;

  static const Entitlements free = Entitlements._(
    tier: SubscriptionTier.free,
    maxFriends: 5,
    maxAlbumPhotos: 3,
    canUseUniqueUsername: false,
    canCustomizeProfile: false,
    canUseGifs: false,
    canCreateRooms: false,
  );

  static const Entitlements plus = Entitlements._(
    tier: SubscriptionTier.plus,
    maxFriends: 50,
    maxAlbumPhotos: 9,
    canUseUniqueUsername: true,
    canCustomizeProfile: false,
    canUseGifs: false,
    canCreateRooms: false,
  );

  static const Entitlements pro = Entitlements._(
    tier: SubscriptionTier.pro,
    maxFriends: -1,
    maxAlbumPhotos: 20,
    canUseUniqueUsername: true,
    canCustomizeProfile: true,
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
        'До 50 друзей',
        'Уникальный @username',
        'До 9 фото в альбоме',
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
        'Безлимит друзей',
        'Уникальный @username',
        'До 20 фото и GIF в альбоме',
        'Оформление профиля: шапка и стикеры',
        'Создание чат-комнат',
      ],
    ),
  ];
}
