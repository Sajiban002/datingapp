import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Управление колодой свайпов извне (кнопки «нравится / не нравится»).
class SwipeDeckController {
  _SwipeDeckState? _state;

  void _attach(_SwipeDeckState s) => _state = s;
  void _detach(_SwipeDeckState s) {
    if (identical(_state, s)) _state = null;
  }

  bool get isAttached => _state != null;

  void swipeLeft() => _state?._programmaticSwipe(false);
  void swipeRight() => _state?._programmaticSwipe(true);
}

/// Лёгкая колода карточек в стиле Tinder без сторонних пакетов.
///
/// Почему не пакет: `appinio_swiper` на Flutter Web вызывает повторный вход
/// в MouseTracker (assert `mouse_tracker.dart:199`), из-за чего ломается
/// перетаскивание мышью и спамятся ошибки. Здесь — только `GestureDetector`
/// с `onPan*`, который не использует `MouseRegion` и работает на вебе.
///
/// Колода сама ведёт внутренний индекс (ровно +1 за свайп), поэтому баг
/// «пропускает каждого второго» в принципе невозможен.
class SwipeDeck extends StatefulWidget {
  const SwipeDeck({
    super.key,
    required this.itemCount,
    required this.cardBuilder,
    required this.onSwipe,
    this.onDrag,
    this.onStackFinished,
    this.controller,
    this.threshold = 95,
    this.maxAngleDeg = 16,
    this.backgroundCards = 2,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) cardBuilder;

  /// Вызывается, когда карточка [index] улетает. [isLike] — вправо/влево.
  final void Function(int index, bool isLike) onSwipe;

  /// Текущее смещение верхней карточки (для оверлея «нравится / нет»).
  final void Function(Offset offset)? onDrag;

  /// Карточки закончились.
  final VoidCallback? onStackFinished;

  final SwipeDeckController? controller;
  final double threshold;
  final double maxAngleDeg;
  final int backgroundCards;

  @override
  State<SwipeDeck> createState() => _SwipeDeckState();
}

class _SwipeDeckState extends State<SwipeDeck>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  Offset _drag = Offset.zero;
  Size _size = Size.zero;

  late final AnimationController _anim;
  Animation<Offset>? _track;

  // null — пружинный возврат (без свайпа); true/false — улёт с записью лайка.
  bool? _pendingLike;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )
      ..addListener(() {
        final t = _track;
        if (t != null) {
          setState(() => _drag = t.value);
          widget.onDrag?.call(_drag);
        }
      })
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _onAnimDone();
      });
  }

  @override
  void didUpdateWidget(covariant SwipeDeck old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller?._detach(this);
      widget.controller?._attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    _anim.dispose();
    super.dispose();
  }

  // ── Жесты ────────────────────────────────────────────────────────────
  void _onPanStart(DragStartDetails _) {
    if (_animating) return;
    _anim.stop();
    _track = null;
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_animating) return;
    setState(() => _drag += d.delta);
    widget.onDrag?.call(_drag);
  }

  void _onPanEnd(DragEndDetails d) {
    if (_animating) return;
    final dx = _drag.dx;
    final vx = d.velocity.pixelsPerSecond.dx;
    final pastThreshold = dx.abs() > widget.threshold;
    final flung = vx.abs() > 850;
    if (pastThreshold || flung) {
      _fly(pastThreshold ? dx > 0 : vx > 0);
    } else {
      _springBack();
    }
  }

  // ── Анимации ─────────────────────────────────────────────────────────
  void _springBack() {
    _pendingLike = null;
    _track = Tween<Offset>(begin: _drag, end: Offset.zero).animate(
      CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic),
    );
    _anim.forward(from: 0);
  }

  void _fly(bool like) {
    _animating = true;
    _pendingLike = like;
    final w = _size.width <= 0 ? 400.0 : _size.width;
    final target = Offset((like ? 1 : -1) * w * 1.6, _drag.dy + 80);
    _track = Tween<Offset>(begin: _drag, end: target).animate(
      CurvedAnimation(parent: _anim, curve: Curves.easeOut),
    );
    _anim.forward(from: 0);
  }

  void _programmaticSwipe(bool like) {
    if (_animating || _index >= widget.itemCount) return;
    _fly(like);
  }

  void _onAnimDone() {
    final like = _pendingLike;
    _track = null;
    if (like != null) {
      final swipedIndex = _index;
      widget.onSwipe(swipedIndex, like);
      _index++;
      _pendingLike = null;
      _animating = false;
      setState(() => _drag = Offset.zero);
      widget.onDrag?.call(Offset.zero);
      if (_index >= widget.itemCount) widget.onStackFinished?.call();
    } else {
      _animating = false;
      setState(() => _drag = Offset.zero);
      widget.onDrag?.call(Offset.zero);
    }
  }

  // ── Отрисовка ────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = Size(constraints.maxWidth, constraints.maxHeight);
        if (_index >= widget.itemCount) return const SizedBox.shrink();

        final children = <Widget>[];

        // Фоновые карточки (сзади), от самой дальней к ближней.
        final lastBg = math.min(
            _index + widget.backgroundCards, widget.itemCount - 1);
        for (var i = lastBg; i > _index; i--) {
          final depth = i - _index; // 1..N
          // Чем ближе верхняя карта к порогу, тем сильнее «подъезжает» фон.
          final progress =
              (_drag.dx.abs() / (widget.threshold * 1.4)).clamp(0.0, 1.0);
          final scale = 1 - 0.045 * depth + 0.045 * progress * (depth == 1 ? 1 : 0);
          final dy = 20.0 * depth - 20.0 * progress * (depth == 1 ? 1 : 0);
          children.add(Positioned.fill(
            key: ValueKey('bg-$i'),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.scale(
                scale: scale,
                child: IgnorePointer(child: widget.cardBuilder(context, i)),
              ),
            ),
          ));
        }

        // Верхняя (активная) карточка.
        final angle =
            (_size.width <= 0 ? 0.0 : _drag.dx / _size.width) *
                widget.maxAngleDeg *
                math.pi /
                180;
        children.add(Positioned.fill(
          key: ValueKey('top-$_index'),
          child: Transform.translate(
            offset: _drag,
            child: Transform.rotate(
              angle: angle,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: _onPanStart,
                onPanUpdate: _onPanUpdate,
                onPanEnd: _onPanEnd,
                child: widget.cardBuilder(context, _index),
              ),
            ),
          ),
        ));

        return Stack(fit: StackFit.expand, children: children);
      },
    );
  }
}
