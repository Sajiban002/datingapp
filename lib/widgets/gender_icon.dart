import 'package:dating_app/models/user_model.dart';
import 'package:flutter/material.dart';

/// Small gender indicator shown next to a username.
/// Returns [SizedBox.shrink] if gender is null or [Gender.other].
class GenderIcon extends StatelessWidget {
  const GenderIcon({
    super.key,
    required this.gender,
    this.size = 14.0,
    this.onDark = false,
  });

  final Gender? gender;
  final double size;

  /// Set to true when the icon sits on a dark/photo background (white tint).
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    if (gender == null) return const SizedBox.shrink();

    IconData? icon;
    Color color;

    switch (gender!) {
      case Gender.male:
        icon = Icons.male_rounded;
        color = onDark
            ? const Color(0xFF90CAF9) // light-blue on dark
            : const Color(0xFF1E88E5); // blue on light
        break;
      case Gender.female:
        icon = Icons.female_rounded;
        color = onDark
            ? const Color(0xFFF48FB1) // light-pink on dark
            : const Color(0xFFE91E8C); // pink on light
        break;
      case Gender.other:
        return const SizedBox.shrink();
    }

    return Icon(icon, size: size, color: color);
  }
}
