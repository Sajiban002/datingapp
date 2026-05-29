import 'package:flutter/material.dart';

/// Даёт виджету плавную «отдачу» при нажатии — лёгкое уменьшение масштаба,
/// как в Telegram/Freedom. Анимация короткая (110 мс) и не лагает.
///
/// Два режима:
///  • Если [onTap]/[onLongPress] заданы — Pressable сам обрабатывает нажатие
///    (для своих кастомных кнопок/карточек).
///  • Если они не заданы, но внутри лежит обычная кнопка (ElevatedButton и т.п.) —
///    Pressable только анимирует масштаб через [Listener] и НЕ перехватывает
///    жест, поэтому внутренняя кнопка продолжает работать как обычно.
///
/// [enabled] = false полностью отключает эффект (для disabled-состояния).
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _setDown(bool v) {
    if (!widget.enabled || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final scaled = AnimatedScale(
      scale: _down && widget.enabled ? widget.scale : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: widget.child,
    );

    final ownsTap = widget.onTap != null || widget.onLongPress != null;

    if (ownsTap) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setDown(true),
        onTapUp: (_) => _setDown(false),
        onTapCancel: () => _setDown(false),
        onTap: widget.enabled ? widget.onTap : null,
        onLongPress: widget.enabled ? widget.onLongPress : null,
        child: scaled,
      );
    }

    // Пассивный режим: только визуальная отдача, жест не перехватываем.
    return Listener(
      onPointerDown: (_) => _setDown(true),
      onPointerUp: (_) => _setDown(false),
      onPointerCancel: (_) => _setDown(false),
      child: scaled,
    );
  }
}
