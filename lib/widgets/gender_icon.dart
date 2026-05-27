import 'package:dating_app/models/user_model.dart';
import 'package:flutter/material.dart';

class GenderIcon extends StatelessWidget {
  const GenderIcon({
    super.key,
    required this.gender,
    this.size = 14.0,
    this.onDark = false,
  });

  final Gender? gender;
  final double size;

  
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
            ? const Color(0xFF90CAF9) 
            : const Color(0xFF1E88E5); 
        break;
      case Gender.female:
        icon = Icons.female_rounded;
        color = onDark
            ? const Color(0xFFF48FB1) 
            : const Color(0xFFE91E8C); 
        break;
      case Gender.other:
        return const SizedBox.shrink();
    }

    return Icon(icon, size: size, color: color);
  }
}
