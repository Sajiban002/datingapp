import 'package:dating_app/models/subscription.dart';
import 'package:flutter/material.dart';

/// Способ отрисовки рамки вокруг аватара-«кружка».
///
/// [none] — без рамки (тонкое нейтральное кольцо).
/// PLUS — статичные цветные кольца ([solid], [gradientRing]) и мягкое
/// вращение градиента ([rotating]).
/// PRO — «крутые» анимированные эффекты: пламя, биение сердца, пульс,
/// орбита-искры и радужный перелив.
enum AvatarFrameKind {
  none,
  solid,
  gradientRing,
  rotating,
  fire,
  heartbeat,
  pulse,
  orbit,
  rainbow,
}

/// Описание одной рамки аватара из каталога. Хранится на пользователе одним
/// строковым ключом [id] (поле `avatarFrame` в Firestore).
class AvatarFrame {
  const AvatarFrame({
    required this.id,
    required this.label,
    required this.minTier,
    required this.kind,
    required this.colors,
  });

  /// Ключ для Firestore (`avatarFrame`).
  final String id;

  /// Человекочитаемое имя для экрана кастомизации.
  final String label;

  /// Минимальный уровень подписки, открывающий рамку.
  final SubscriptionTier minTier;

  final AvatarFrameKind kind;

  /// Палитра рамки. Для одноцветных используется первый цвет.
  final List<Color> colors;

  /// Анимированные рамки требуют [AnimationController] в [AvatarFrameView].
  bool get isAnimated => const {
        AvatarFrameKind.rotating,
        AvatarFrameKind.fire,
        AvatarFrameKind.heartbeat,
        AvatarFrameKind.pulse,
        AvatarFrameKind.orbit,
        AvatarFrameKind.rainbow,
      }.contains(kind);

  /// Премиальная (PRO) рамка — для бейджа «PRO» на экране кастомизации.
  bool get isPro => minTier == SubscriptionTier.pro;

  /// Платная (PLUS и выше).
  bool get isPaid => minTier != SubscriptionTier.free;

  // ── Каталог ────────────────────────────────────────────────────────────
  static const AvatarFrame none = AvatarFrame(
    id: 'none',
    label: 'Без рамки',
    minTier: SubscriptionTier.free,
    kind: AvatarFrameKind.none,
    colors: [Color(0xFFB7B7C2)],
  );

  /// Полный каталог в порядке показа: сначала «без рамки», затем PLUS, затем PRO.
  static const List<AvatarFrame> catalog = [
    none,

    // ── PLUS — цветные кольца ───────────────────────────────────────────
    AvatarFrame(
      id: 'gold',
      label: 'Золото',
      minTier: SubscriptionTier.plus,
      kind: AvatarFrameKind.solid,
      colors: [Color(0xFFFFC042), Color(0xFFFFA000)],
    ),
    AvatarFrame(
      id: 'mint',
      label: 'Мята',
      minTier: SubscriptionTier.plus,
      kind: AvatarFrameKind.solid,
      colors: [Color(0xFF22C58B), Color(0xFF14B89A)],
    ),
    AvatarFrame(
      id: 'ocean',
      label: 'Океан',
      minTier: SubscriptionTier.plus,
      kind: AvatarFrameKind.gradientRing,
      colors: [Color(0xFF3D7EFF), Color(0xFF28E0C8)],
    ),
    AvatarFrame(
      id: 'sunset',
      label: 'Закат',
      minTier: SubscriptionTier.plus,
      kind: AvatarFrameKind.gradientRing,
      colors: [Color(0xFFFF7A8E), Color(0xFFFFB020)],
    ),
    AvatarFrame(
      id: 'aurora',
      label: 'Аврора',
      minTier: SubscriptionTier.plus,
      kind: AvatarFrameKind.rotating,
      colors: [Color(0xFF3D7EFF), Color(0xFF22C58B), Color(0xFF8E7BFF)],
    ),

    // ── PRO — анимированные ─────────────────────────────────────────────
    AvatarFrame(
      id: 'fire',
      label: 'Пламя',
      minTier: SubscriptionTier.pro,
      kind: AvatarFrameKind.fire,
      colors: [Color(0xFFFF3D00), Color(0xFFFF9100), Color(0xFFFFD54F)],
    ),
    AvatarFrame(
      id: 'heartbeat',
      label: 'Сердцебиение',
      minTier: SubscriptionTier.pro,
      kind: AvatarFrameKind.heartbeat,
      colors: [Color(0xFFFF2D55), Color(0xFFFF6B81)],
    ),
    AvatarFrame(
      id: 'pulse',
      label: 'Пульс',
      minTier: SubscriptionTier.pro,
      kind: AvatarFrameKind.pulse,
      colors: [Color(0xFF3D7EFF), Color(0xFF28E0C8)],
    ),
    AvatarFrame(
      id: 'orbit',
      label: 'Орбита',
      minTier: SubscriptionTier.pro,
      kind: AvatarFrameKind.orbit,
      colors: [Color(0xFFC840FF), Color(0xFF8E7BFF)],
    ),
    AvatarFrame(
      id: 'rainbow',
      label: 'Радуга',
      minTier: SubscriptionTier.pro,
      kind: AvatarFrameKind.rainbow,
      colors: [
        Color(0xFFFF3B30),
        Color(0xFFFF9500),
        Color(0xFFFFCC00),
        Color(0xFF34C759),
        Color(0xFF007AFF),
        Color(0xFFAF52DE),
      ],
    ),
  ];

  /// Находит рамку по ключу. Неизвестный/пустой ключ → [none].
  static AvatarFrame byId(String? id) {
    if (id == null || id.isEmpty) return none;
    for (final f in catalog) {
      if (f.id == id) return f;
    }
    return none;
  }
}
