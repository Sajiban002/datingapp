// widgets/profile_card.dart

import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ProfileCard extends StatefulWidget {
  final UserModel user;
  final bool isLocalImage; // <--- ИЗ НОВОГО КОДА: для выбора типа изображения

  const ProfileCard({
    Key? key,
    required this.user,
    this.isLocalImage = false, // <--- ИЗ НОВОГО КОДА: значение по умолчанию
  }) : super(key: key);

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  // Метод для определения цвета настроения из старого кода
  Color _getMoodColor() {
    switch (widget.user.currentMood) {
      case MoodStatus.happy:
        return ColorConstants.brightGreen;
      case MoodStatus.sad:
        return ColorConstants.brightBlue;
      case MoodStatus.angry:
        return ColorConstants.favorite;
      case MoodStatus.flirty:
        return ColorConstants.brightPink;
      case MoodStatus.excited:
        return ColorConstants.star;
      default:
        return ColorConstants.brightGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => UserInfoPage(user: widget.user),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              spreadRadius: 3,
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              // Главное изображение
              Positioned.fill(
                child: _buildMainImage(), // <--- ВЫЗЫВАЕМ ОБНОВЛЕННЫЙ МЕТОД
              ),

              // Улучшенный градиент для читаемости текста
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.1),
                        Colors.black.withOpacity(0.85),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.5, 0.75, 1.0],
                    ),
                  ),
                ),
              ),

              // Анимированный индикатор "Online"
              if (widget.user.isOnline)
                Positioned(
                  top: 20,
                  right: 20,
                  child: ScaleTransition(
                    scale: _pulseAnimation,
                    child: _buildOnlineBadge(),
                  ),
                ),

              // Значок настроения
              if (widget.user.currentMood != null)
                Positioned(
                  top: 20,
                  left: 20,
                  child: _buildMoodBadge(),
                ),

              // Вся текстовая информация о пользователе
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _buildUserInfo(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ОБЪЕДИНЕННЫЙ МЕТОД для отображения изображения
  /// Он использует логику из "нового" кода, но встраивается в структуру "старого"
  Widget _buildMainImage() {
    final String? imageUrl = widget.user.mainPhoto;

    // Случай 1: У пользователя нет фото
    if (imageUrl == null || imageUrl.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [ColorConstants.favorite, ColorConstants.star],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(Icons.person_rounded, size: 120, color: Colors.white.withOpacity(0.7)),
        ),
      );
    }

    // Случай 2: Фото из локальных ассетов (для демо-пользователей)
    if (widget.isLocalImage) {
      return Image.asset(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          // Плейсхолдер на случай ошибки, даже для локального файла
          return Container(color: Colors.grey[300], child: const Center(child: Icon(Icons.broken_image, size: 80)));
        },
      );
    }

    // Случай 3: Фото из сети (основной) с индикатором загрузки и обработкой ошибок
    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          color: Colors.grey[900],
          child: Center(
            child: CircularProgressIndicator(color: ColorConstants.favorite),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [ColorConstants.favorite, ColorConstants.star],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 80, color: Colors.white.withOpacity(0.7)),
                const SizedBox(height: 16),
                Text('Ошибка загрузки фото', style: GoogleFonts.poppins(color: Colors.white70)),
              ],
            ),
          ),
        );
      },
    );
  }

  // Вся нижняя часть карточки (без изменений из старого кода)
  Widget _buildUserInfo() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  widget.user.nameAndAge,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    shadows: [Shadow(blurRadius: 10.0, color: Colors.black.withOpacity(0.7))],
                  ),
                ),
              ),
              if (widget.user.isVerified) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [ColorConstants.star, ColorConstants.brightBlue]),
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: ColorConstants.star.withOpacity(0.5), blurRadius: 12)],
                  ),
                  child: const Icon(Icons.verified_rounded, color: Colors.white, size: 22),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (widget.user.city != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    widget.user.city!,
                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (widget.user.about != null)
            Text(
              widget.user.about!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(color: Colors.white.withOpacity(0.95), fontSize: 14, height: 1.5),
            ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.25),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.white.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.touch_app_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Нажмите для подробностей',
                    style: GoogleFonts.poppins(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Значок "Online" (без изменений из старого кода)
  Widget _buildOnlineBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: ColorConstants.active,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [BoxShadow(color: ColorConstants.active.withOpacity(0.6), blurRadius: 12)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text('Online', style: GoogleFonts.poppins(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // Значок настроения (без изменений из старого кода)
  Widget _buildMoodBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [BoxShadow(color: _getMoodColor().withOpacity(0.5), blurRadius: 15)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.user.moodEmoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          Text(
            widget.user.moodName,
            style: GoogleFonts.poppins(color: _getMoodColor(), fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ],
      ),
    );
  }
}