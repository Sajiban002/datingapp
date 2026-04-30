
import 'package:flutter/material.dart';

class RoomTheme {
  final String id;
  final String label;
  final String emoji;

  final Color swatch;

  final Color background;
  final Color appBarBg;
  final Color composerBg;
  final Color surfaceCard;
  final Color systemBubble;
  final Color border;

  final Color mineBubble;
  final Color otherBubble;

  final Color textColor;
  final Color subtleText;

  final bool isDark;

  const RoomTheme({
    required this.id,
    required this.label,
    required this.emoji,
    required this.swatch,
    required this.background,
    required this.appBarBg,
    required this.composerBg,
    required this.surfaceCard,
    required this.systemBubble,
    required this.border,
    required this.mineBubble,
    required this.otherBubble,
    required this.textColor,
    required this.subtleText,
    this.isDark = false,
  });
}

const List<RoomTheme> roomThemes = [
  RoomTheme(
    id: 'default',
    label: 'Классика',
    emoji: '⚪',
    swatch: Color(0xFFF2F2F4),
    background: Color(0xFFF8F8FA),
    appBarBg: Color(0xFFFFFFFF),
    composerBg: Color(0xFFFFFFFF),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFEDEDEF),
    border: Color(0xFFE6E6EA),
    mineBubble: Color(0xFFFFE1E6),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF6B6B74),
  ),
  RoomTheme(
    id: 'yellow',
    label: 'Жёлтый',
    emoji: '🌼',
    swatch: Color(0xFFFFE27A),
    background: Color(0xFFFFF8DB),
    appBarBg: Color(0xFFFFF1B8),
    composerBg: Color(0xFFFFF1B8),
    surfaceCard: Color(0xFFFFFCE8),
    systemBubble: Color(0xFFFFEEAC),
    border: Color(0xFFF2E3A1),
    mineBubble: Color(0xFFFFDA5E),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF7A671A),
  ),
  RoomTheme(
    id: 'pink',
    label: 'Розовый',
    emoji: '🌸',
    swatch: Color(0xFFFFB6C1),
    background: Color(0xFFFFF1F4),
    appBarBg: Color(0xFFFFDEE5),
    composerBg: Color(0xFFFFDEE5),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFFFD8E0),
    border: Color(0xFFFFC5D0),
    mineBubble: Color(0xFFFFB6C1),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF8A4956),
  ),
  RoomTheme(
    id: 'mint',
    label: 'Мята',
    emoji: '🌿',
    swatch: Color(0xFFB5E8D4),
    background: Color(0xFFEFFAF4),
    appBarBg: Color(0xFFDBF2E7),
    composerBg: Color(0xFFDBF2E7),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFD2EFDF),
    border: Color(0xFFBDE2CD),
    mineBubble: Color(0xFFB5E8D4),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF3F6A57),
  ),
  RoomTheme(
    id: 'sky',
    label: 'Небо',
    emoji: '🌤',
    swatch: Color(0xFFB3DCF7),
    background: Color(0xFFEDF7FD),
    appBarBg: Color(0xFFD4EBF9),
    composerBg: Color(0xFFD4EBF9),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFCEE6F5),
    border: Color(0xFFBBD7EA),
    mineBubble: Color(0xFFB3DCF7),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF3E617B),
  ),
  RoomTheme(
    id: 'lavender',
    label: 'Лаванда',
    emoji: '💜',
    swatch: Color(0xFFD0C4F5),
    background: Color(0xFFF3EFFB),
    appBarBg: Color(0xFFE1D8F7),
    composerBg: Color(0xFFE1D8F7),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFDDD1F3),
    border: Color(0xFFC9BEE5),
    mineBubble: Color(0xFFD0C4F5),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF5D4C85),
  ),
  RoomTheme(
    id: 'peach',
    label: 'Персик',
    emoji: '🍑',
    swatch: Color(0xFFFFC8A5),
    background: Color(0xFFFFF3E8),
    appBarBg: Color(0xFFFFDFC8),
    composerBg: Color(0xFFFFDFC8),
    surfaceCard: Color(0xFFFFFFFF),
    systemBubble: Color(0xFFFFDBBF),
    border: Color(0xFFF5CBAB),
    mineBubble: Color(0xFFFFC8A5),
    otherBubble: Color(0xFFFFFFFF),
    textColor: Color(0xFF161616),
    subtleText: Color(0xFF8A5A3B),
  ),
  RoomTheme(
    id: 'dark',
    label: 'Тёмная',
    emoji: '🌙',
    swatch: Color(0xFF2A2A2E),
    background: Color(0xFF111113),
    appBarBg: Color(0xFF1A1A1D),
    composerBg: Color(0xFF1A1A1D),
    surfaceCard: Color(0xFF24242A),
    systemBubble: Color(0xFF24242A),
    border: Color(0xFF34343B),
    mineBubble: Color(0xFF3B3B44),
    otherBubble: Color(0xFF24242A),
    textColor: Color(0xFFFFFFFF),
    subtleText: Color(0xFFBDBDC6),
    isDark: true,
  ),
];

RoomTheme roomThemeById(String? id) {
  if (id == null || id.isEmpty) return roomThemes.first;
  return roomThemes.firstWhere(
    (t) => t.id == id,
    orElse: () => roomThemes.first,
  );
}
