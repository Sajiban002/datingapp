import 'dart:async';
import 'dart:collection';

import 'package:dating_app/services/dnd_service.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Lightweight in-app top banner used to surface new messages, likes, and other
/// transient updates without relying on the OS notification tray.
///
/// API is intentionally tiny:
///   InAppBanner.show(BannerPayload(...));
///
/// The service de-duplicates and throttles per-key so a chatty sender can't
/// spam the banner stack.
class InAppBanner {
  InAppBanner._();

  /// Global navigator key wired into the root [MaterialApp] in `main.dart`.
  /// We need it to insert overlay entries from background streams and to
  /// route taps (open chat, open profile).
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Min delay between consecutive banners for the same logical key
  /// (e.g. the same sender). Prevents animation spam.
  static const Duration _throttle = Duration(seconds: 4);

  static final Map<String, DateTime> _lastShownByKey = HashMap();
  static OverlayEntry? _current;

  static void show(BannerPayload payload) {
    // Режим «Не беспокоить» — гасим все баннеры (звонки идут отдельно).
    if (DndService.instance.isOn) return;

    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) return;

    final now = DateTime.now();
    final last = _lastShownByKey[payload.throttleKey];
    if (last != null && now.difference(last) < _throttle) {
      // Silent skip — keeps spammy senders from flooding the screen.
      return;
    }
    _lastShownByKey[payload.throttleKey] = now;

    // Replace any in-flight banner so the newest event always wins.
    _current?.remove();
    _current = null;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BannerOverlay(
        payload: payload,
        onDismiss: () {
          if (_current == entry) _current = null;
          entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  /// Drops the throttle cache (e.g. on logout).
  static void reset() {
    _lastShownByKey.clear();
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
  });

  final String throttleKey;
  final String title;
  final String body;
  final String? avatarUrl;
  final IconData? icon;
  final Color? accentColor;
  final VoidCallback? onTap;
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

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    _autoDismiss = Timer(const Duration(seconds: 4), _dismiss);
  }

  @override
  void dispose() {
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
                                if (widget.payload.body.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.payload.body,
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
                          const SizedBox(width: 4),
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
