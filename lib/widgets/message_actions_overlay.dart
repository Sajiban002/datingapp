import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class MessageAction {
  const MessageAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

class MessageActionsOverlay {
  static Future<void> show({
    required BuildContext context,
    required Rect originRect,
    required Widget bubble,
    required List<MessageAction> actions,
    required bool isMe,
  }) async {
    HapticFeedback.mediumImpact();
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ActionsLayer(
        originRect: originRect,
        bubble: bubble,
        actions: actions,
        isMe: isMe,
        onDismiss: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }
}

class _ActionsLayer extends StatefulWidget {
  const _ActionsLayer({
    required this.originRect,
    required this.bubble,
    required this.actions,
    required this.isMe,
    required this.onDismiss,
  });

  final Rect originRect;
  final Widget bubble;
  final List<MessageAction> actions;
  final bool isMe;
  final VoidCallback onDismiss;

  @override
  State<_ActionsLayer> createState() => _ActionsLayerState();
}

class _ActionsLayerState extends State<_ActionsLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    await _ctrl.reverse();
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final origin = widget.originRect;

    const menuWidth = 220.0;
    final menuHeight = widget.actions.length * 46.0 + 8;
    // Cap the visible bubble height so very long messages or tall media never
    // push the actions menu off-screen.
    final maxBubbleHeight = size.height * 0.42;
    final visibleHeight =
        origin.height > maxBubbleHeight ? maxBubbleHeight : origin.height;
    final scaledHeight = visibleHeight * 1.04;

    double menuLeft = widget.isMe
        ? origin.right - menuWidth
        : origin.left;
    menuLeft = menuLeft.clamp(12.0, size.width - menuWidth - 12);

    double bubbleTop = origin.top;
    double menuTop = bubbleTop + scaledHeight + 8;

    final totalNeeded =
        scaledHeight + 8 + menuHeight + 24 + MediaQuery.of(context).padding.bottom;
    if (bubbleTop + totalNeeded > size.height) {
      bubbleTop = size.height - totalNeeded;
      if (bubbleTop < MediaQuery.of(context).padding.top + 12) {
        bubbleTop = MediaQuery.of(context).padding.top + 12;
      }
      menuTop = bubbleTop + scaledHeight + 8;
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_ctrl.value);
        final menuT = Curves.easeOutBack
            .transform(_ctrl.value.clamp(0.0, 1.0).toDouble());
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _dismiss,
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 10 * t,
                    sigmaY: 10 * t,
                  ),
                  child: Container(
                    color: Colors.black.withOpacity(0.45 * t),
                  ),
                ),
              ),
            ),
            Positioned(
              left: origin.left,
              top: bubbleTop,
              width: origin.width,
              child: Transform.scale(
                scale: 1.0 + 0.04 * t,
                alignment: widget.isMe
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: IgnorePointer(child: widget.bubble),
              ),
            ),
            Positioned(
              left: menuLeft,
              top: menuTop,
              width: menuWidth,
              child: Opacity(
                opacity: menuT.clamp(0.0, 1.0).toDouble(),
                child: Transform.scale(
                  scale:
                      0.85 + 0.15 * menuT.clamp(0.0, 1.0).toDouble(),
                  alignment: widget.isMe
                      ? Alignment.topRight
                      : Alignment.topLeft,
                  child: _MenuCard(
                    actions: widget.actions,
                    onAction: (action) async {
                      await _ctrl.reverse();
                      widget.onDismiss();
                      action.onTap();
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.actions, required this.onAction});
  final List<MessageAction> actions;
  final void Function(MessageAction) onAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        isDark ? const Color(0xFF1F1F28) : Colors.white;
    final divider = isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.black.withOpacity(0.06);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.30),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < actions.length; i++) ...[
              _ActionTile(
                action: actions[i],
                onTap: () => onAction(actions[i]),
              ),
              if (i < actions.length - 1)
                Container(height: 0.6, color: divider),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action, required this.onTap});
  final MessageAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = action.destructive
        ? const Color(0xFFFF4D6D)
        : (isDark ? Colors.white : Colors.black87);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                action.label,
                style: GoogleFonts.poppins(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            Icon(action.icon, size: 19, color: color),
          ],
        ),
      ),
    );
  }
}
