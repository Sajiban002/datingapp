import 'dart:async';

import 'package:dating_app/services/dnd_service.dart';
import 'package:dating_app/services/notification_settings_service.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Lightweight in-app top banner used to surface new messages, likes, and other
/// transient updates without relying on the OS notification tray.
///
/// API is intentionally tiny:
///   InAppBanner.show(BannerPayload(...));
///
/// Анти-спам: одновременно виден только один баннер. Пока он висит, новые
/// события не плодят баннеры, а увеличивают счётчик «ещё N» на текущем. Между
/// баннерами выдерживается пауза [_minGap] — лишние события в паузе
/// игнорируются. Категории можно отключать в настройках уведомлений.
class InAppBanner {
  InAppBanner._();

  /// Global navigator key wired into the root [MaterialApp] in `main.dart`.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Минимальная пауза между появлениями баннеров.
  static const Duration _minGap = Duration(seconds: 5);

  static DateTime? _lastShownAt;
  static OverlayEntry? _current;
  static _BannerOverlayState? _currentState;

  static void show(BannerPayload payload) {
    // Режим «Не беспокоить» — гасим все баннеры (звонки идут отдельно).
    if (DndService.instance.isOn) return;

    // Категория отключена в настройках уведомлений — молча пропускаем.
    final cat = payload.category;
    if (cat != null && !NotificationSettingsService.instance.isEnabled(cat)) {
      return;
    }

    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) return;

    // Баннер уже виден — не плодим новые, а копим счётчик «ещё N».
    if (_current != null && _currentState != null) {
      _currentState!.addExtra();
      return;
    }

    // Анти-спам: не чаще одного баннера в [_minGap]. В паузе между баннерами
    // лишние события игнорируем — экран не заливается уведомлениями.
    final now = DateTime.now();
    if (_lastShownAt != null && now.difference(_lastShownAt!) < _minGap) {
      return;
    }
    _lastShownAt = now;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BannerOverlay(
        payload: payload,
        onDismiss: () {
          if (_current == entry) {
            _current = null;
            _currentState = null;
          }
          entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  /// Drops the throttle cache and any visible banner (e.g. on logout).
  static void reset() {
    _lastShownAt = null;
    _currentState = null;
    _current?.remove();
    _current = null;
  }
}

class BannerPayload {
  BannerPayload({
    required this.throttleKey,
    required this.title,
    required this.body,
    this.avatarUrl,
    this.icon,
    this.accentColor,
    this.onTap,
    this.category,
  });

  final String throttleKey;
  final String title;
  final String body;
  final String? avatarUrl;
  final IconData? icon;
  final Color? accentColor;
  final VoidCallback? onTap;

  /// Категория для проверки настроек уведомлений. null — показывать всегда.
  final NotifCategory? category;
}

class _BannerOverlay extends StatefulWidget {
  const _BannerOverlay({required this.payload, required this.onDismiss});
  final BannerPayload payload;
  final VoidCallback onDismiss;

  @override
  State<_BannerOverlay> createState() => _BannerOverlayState();
}

class _BannerOverlayState extends State<_BannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -1.2),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
  late final Animation<double> _fade =
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);

  Timer? _autoDismiss;
  double _dragDy = 0;

  /// Сколько ещё событий пришло, пока баннер висит.
  int _extra = 0;

  @override
  void initState() {
    super.initState();
    InAppBanner._currentState = this;
    _ctrl.forward();
    _autoDismiss = Timer(const Duration(seconds: 5), _dismiss);
  }

  /// Вызывается сервисом, когда во время показа приходит ещё одно событие.
  void addExtra() {
    if (!mounted) return;
    setState(() => _extra++);
  }

  @override
  void dispose() {
    if (InAppBanner._currentState == this) InAppBanner._currentState = null;
    _autoDismiss?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    _autoDismiss?.cancel();
    if (!_ctrl.isDismissed) {
      await _ctrl.reverse();
    }
    if (mounted) widget.onDismiss();
  }

  void _handleTap() {
    final tap = widget.payload.onTap;
    _dismiss();
    if (tap != null) tap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final accent = widget.payload.accentColor ?? scheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1F1F26) : Colors.white;

    // Текст «ещё N» при накоплении.
    final body = _extra > 0
        ? 'и ещё $_extra ${_plural(_extra)}'
        : widget.payload.body;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _fade,
              child: Transform.translate(
                offset: Offset(0, _dragDy.clamp(-200.0, 0.0)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) {
                    if (d.delta.dy < 0 || _dragDy < 0) {
                      setState(() => _dragDy += d.delta.dy);
                    }
                  },
                  onVerticalDragEnd: (_) {
                    if (_dragDy < -30) {
                      _dismiss();
                    } else {
                      setState(() => _dragDy = 0);
                    }
                  },
                  onTap: _handleTap,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.18),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                        border: Border.all(
                          color: scheme.onSurface.withOpacity(0.06),
                        ),
                      ),
                      child: Row(
                        children: [
                          _Leading(
                            avatarUrl: widget.payload.avatarUrl,
                            icon: widget.payload.icon,
                            accent: accent,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.payload.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                if (body.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      color:
                                          scheme.onSurface.withOpacity(0.72),
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (_extra > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '+$_extra',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          else
                            Container(
                              width: 4,
                              height: 36,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _plural(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'уведомление';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return 'уведомления';
    }
    return 'уведомлений';
  }
}

class _Leading extends StatelessWidget {
  const _Leading({
    required this.avatarUrl,
    required this.icon,
    required this.accent,
  });
  final String? avatarUrl;
  final IconData? icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: 20,
        backgroundColor: accent.withOpacity(0.15),
        backgroundImage: NetworkImage(avatarUrl!),
      );
    }
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: accent.withOpacity(0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(icon ?? Icons.notifications_rounded, color: accent, size: 22),
    );
  }
}
