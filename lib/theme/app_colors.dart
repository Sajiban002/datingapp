
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Единственный акцент приложения — уверенный коралл-красный.
  // Используется точечно (кнопки, активные иконки), не заливает экран.
  static const Color brand = Color(0xFFF54E5E);
  static const Color brandDark = Color(0xFFE03B4C);
  // Очень мягкий, почти нейтральный тон акцента для фонов чипов/бейджей —
  // без «жвачного» розового.
  static const Color brandSoft = Color(0xFFFFEAEC);

  // Чистые холодно-нейтральные поверхности вместо тёплого бежевого.
  static const Color background = Color(0xFFF6F7F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFEEF0F3);

  static const Color textPrimary = Color(0xFF14151A);
  static const Color textSecondary = Color(0xFF565A63);
  static const Color textMuted = Color(0xFF9296A1);

  // Тонкие нейтральные границы — почти незаметны, как в современных приложениях.
  static const Color border = Color(0xFFE7E9ED);
  static const Color divider = Color(0xFFEDEFF2);

  static const Color success = Color(0xFF1FBF75);
  static const Color warning = Color(0xFFE9A21A);
  static const Color error = Color(0xFFEF4D4D);
  static const Color info = Color(0xFF3B82F6);

  static const Color online = success;
  static const Color overlay = Color(0x6614151A);
}

class AppColorsDark {
  AppColorsDark._();

  static const Color brand = Color(0xFFFF6571);
  static const Color brandDark = Color(0xFFF54E5E);
  static const Color brandSoft = Color(0x2EFF6571);

  // Холодные нейтральные тёмные поверхности (без коричневого оттенка).
  static const Color background = Color(0xFF0C0D11);
  static const Color surface = Color(0xFF17181E);
  static const Color surfaceAlt = Color(0xFF21232B);

  static const Color textPrimary = Color(0xFFF2F3F6);
  static const Color textSecondary = Color(0xFFAEB1BB);
  static const Color textMuted = Color(0xFF6E727C);

  static const Color border = Color(0xFF272932);
  static const Color divider = Color(0xFF1F212A);

  static const Color success = Color(0xFF34CE86);
  static const Color warning = Color(0xFFF2B84B);
  static const Color error = Color(0xFFF26B6B);
  static const Color info = Color(0xFF5CA9FF);

  static const Color online = success;
  static const Color overlay = Color(0x99000000);
}
