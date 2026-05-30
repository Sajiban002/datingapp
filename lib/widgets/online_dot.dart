import 'package:flutter/material.dart';

/// Зелёный кружок «в сети». Показывать только когда пользователь онлайн
/// (см. UserModel.isOnlineNow) и не скрыл статус.
class OnlineDot extends StatelessWidget {
  const OnlineDot({
    super.key,
    this.size = 12,
    this.borderColor = Colors.white,
    this.borderWidth = 2,
  });

  final double size;
  final Color borderColor;
  final double borderWidth;

  static const Color color = Color(0xFF2EE6A1);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
    );
  }
}
