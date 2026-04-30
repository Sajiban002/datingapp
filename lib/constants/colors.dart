
import 'package:flutter/material.dart';
import 'package:dating_app/theme/app_colors.dart';

class ColorConstants {
  static Color primaryColor = AppColors.textPrimary;
  static Color secondary = AppColors.textPrimary;

  static Color close = AppColors.textMuted;
  static Color star = AppColors.info;
  static Color favorite = AppColors.brand;
  static Color active = AppColors.success;

  static Color lightGrey = AppColors.surfaceAlt;

  static Color lightOrange = AppColors.brandSoft;
  static Color brightOrange = AppColors.brand;

  static Color lightBlue = const Color(0xFFE9F1FB);
  static Color brightBlue = AppColors.info;

  static Color lightOrange1 = AppColors.brandSoft;
  static Color brightOrange1 = AppColors.brand;

  static Color lightPurple = AppColors.surfaceAlt;
  static Color brightPurple = AppColors.textSecondary;

  static Color lightPurple1 = AppColors.surfaceAlt;
  static Color brightPurple1 = AppColors.textSecondary;

  static Color lightGreen = const Color(0xFFE7F5EE);
  static Color brightGreen = AppColors.success;

  static Color lightPink = AppColors.brandSoft;
  static Color brightPink = AppColors.brand;
}

Color hexToColor(String hex) {
  assert(RegExp(r'^#([0-9a-fA-F]{6})|([0-9a-fA-F]{8})$').hasMatch(hex));
  return Color(int.parse(hex.substring(1), radix: 16) +
      (hex.length == 7 ? 0xFF000000 : 0x00000000));
}
