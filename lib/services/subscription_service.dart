import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Управление подпиской пользователя.
///
/// Хранит уровень и срок действия прямо в документе users/{uid}.
/// Реальное списание с карты выполняет платёжный провайдер (на бэкенде);
/// здесь — активация уровня после успешной оплаты.
class SubscriptionService {
  SubscriptionService({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  static const String _tag = 'SubscriptionService';
  static const String _users = 'users';

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static final SubscriptionService instance = SubscriptionService();

  /// Текущий действующий уровень (с учётом срока) для пользователя [uid].
  Future<SubscriptionTier> currentTier(String uid) async {
    try {
      final snap = await _db.collection(_users).doc(uid).get();
      if (!snap.exists) return SubscriptionTier.free;
      final user = UserModel.fromFirestore(snap);
      return user.activeTier;
    } catch (e) {
      AppLogger.w(_tag, 'currentTier failed: $e');
      return SubscriptionTier.free;
    }
  }

  /// Поток действующего уровня — удобно для реактивного UI.
  Stream<SubscriptionTier> watchTier(String uid) {
    return _db.collection(_users).doc(uid).snapshots().map((snap) {
      if (!snap.exists) return SubscriptionTier.free;
      return UserModel.fromFirestore(snap).activeTier;
    });
  }

  /// Активирует тариф после успешной оплаты.
  ///
  /// [months] продлевает (или начинает) подписку на указанное число месяцев,
  /// считая от максимума между «сейчас» и текущим сроком (продление не сгорает).
  Future<DateTime> activate({
    required SubscriptionTier tier,
    required int months,
    String? uid,
  }) async {
    final userId = uid ?? _auth.currentUser?.uid;
    if (userId == null) {
      throw StateError('Нет авторизованного пользователя');
    }
    if (tier == SubscriptionTier.free) {
      throw ArgumentError('Бесплатный уровень не требует активации');
    }

    final ref = _db.collection(_users).doc(userId);
    final now = DateTime.now();

    final until = await _db.runTransaction<DateTime>((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data() ?? const <String, dynamic>{};

      final existingTier =
          SubscriptionTierX.fromRaw(data['subscriptionTier'] as String?);
      final existingUntil =
          (data['subscriptionUntil'] as Timestamp?)?.toDate();

      // Если продлеваем тот же уровень и он ещё активен — добавляем к остатку.
      DateTime base = now;
      if (existingTier == tier &&
          existingUntil != null &&
          existingUntil.isAfter(now)) {
        base = existingUntil;
      }
      final newUntil = DateTime(base.year, base.month + months, base.day,
          base.hour, base.minute, base.second);

      tx.set(
        ref,
        {
          'subscriptionTier': tier.raw,
          'subscriptionUntil': Timestamp.fromDate(newUntil),
          // Новая/продлённая подписка снова продлевается автоматически.
          'subscriptionCancelled': false,
          'subscriptionUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return newUntil;
    });

    AppLogger.i(_tag, 'activate ${tier.raw} for $userId until $until');
    return until;
  }

  /// Отмена подписки.
  ///
  /// Важно: отмена НЕ забирает доступ сразу. Списания прекращаются
  /// (автопродление выключается), но платный уровень действует до конца
  /// уже оплаченного периода — до `subscriptionUntil`. По истечении срока
  /// геттер [UserModel.activeTier] сам вернёт `free`.
  ///
  /// Если оплаченный период уже истёк (или срока нет) — сразу на бесплатный.
  Future<void> cancel({String? uid}) async {
    final userId = uid ?? _auth.currentUser?.uid;
    if (userId == null) return;
    final ref = _db.collection(_users).doc(userId);

    final snap = await ref.get();
    final until = (snap.data()?['subscriptionUntil'] as Timestamp?)?.toDate();
    final stillActive = until != null && until.isAfter(DateTime.now());

    if (stillActive) {
      // Оставляем уровень и срок, лишь выключаем автопродление.
      await ref.set({
        'subscriptionCancelled': true,
        'subscriptionUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      AppLogger.i(_tag, 'cancel: $userId keeps access until $until');
    } else {
      // Нечего сохранять — переводим на бесплатный уровень.
      await ref.set({
        'subscriptionTier': SubscriptionTier.free.raw,
        'subscriptionUntil': null,
        'subscriptionCancelled': false,
        'subscriptionUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      AppLogger.i(_tag, 'cancel: $userId downgraded to free');
    }
  }

  /// Сохраняет маскированную карту покупателя для показа в настройках.
  /// Никогда не храним полный номер/CVC — только бренд, последние 4 и срок.
  Future<void> saveCard(PaymentCard card, {String? uid}) async {
    final userId = uid ?? _auth.currentUser?.uid;
    if (userId == null) return;
    await _db.collection(_users).doc(userId).set({
      'paymentCard': card.toMap(),
    }, SetOptions(merge: true));
  }

  /// Удаляет привязанную карту.
  Future<void> removeCard({String? uid}) async {
    final userId = uid ?? _auth.currentUser?.uid;
    if (userId == null) return;
    await _db.collection(_users).doc(userId).set({
      'paymentCard': FieldValue.delete(),
    }, SetOptions(merge: true));
  }
}
