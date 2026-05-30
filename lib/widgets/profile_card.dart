import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:dating_app/widgets/online_dot.dart';
import 'package:flutter/material.dart';

/// Карточка анкеты в ленте свайпа. Чистый, «как в популярных приложениях»
/// вид: крупное фото, мягкий градиент снизу, имя/возраст, аккуратные чипы
/// (город, статус, музыкальный вкус) без лишнего розового шума.
class ProfileCard extends StatelessWidget {
  final UserModel user;
  final bool isLocalImage;

  const ProfileCard({
    Key? key,
    required this.user,
    this.isLocalImage = false,
  }) : super(key: key);

  static const double _radius = 28;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => UserInfoPage(user: user)),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.16),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildMainImage(),
              _buildOverlay(),
              if ((user.photoAlbum?.length ?? 0) > 1)
                Positioned(
                  top: 14,
                  right: 14,
                  child: _GlassChip(
                    icon: Icons.photo_library_rounded,
                    label: '${user.photoAlbum!.length}',
                  ),
                ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: _buildUserInfo(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainImage() {
    final String? imageUrl = user.mainPhoto;

    if (imageUrl == null || imageUrl.isEmpty) {
      return Container(
        color: AppColors.surfaceAlt,
        child: const Center(
          child:
              Icon(Icons.person_rounded, size: 96, color: AppColors.textMuted),
        ),
      );
    }

    if (isLocalImage) {
      return Image.asset(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          color: AppColors.surfaceAlt,
          child: const Center(
            child: Icon(Icons.broken_image_rounded,
                size: 64, color: AppColors.textMuted),
          ),
        ),
      );
    }

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          color: AppColors.surfaceAlt,
          child: const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          ),
        );
      },
      errorBuilder: (_, __, ___) => Container(
        color: AppColors.surfaceAlt,
        child: const Center(
          child: Icon(Icons.error_outline_rounded,
              size: 64, color: AppColors.textMuted),
        ),
      ),
    );
  }

  Widget _buildOverlay() {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.transparent,
              Color(0x11000000),
              Color(0xCC000000),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.5, 0.74, 1.0],
          ),
        ),
      ),
    );
  }

  Widget _buildUserInfo(BuildContext context) {
    final albums = user.favoriteAlbums ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                user.nameAndAge,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  height: 1.1,
                  shadows: [
                    Shadow(color: Color(0x66000000), blurRadius: 8),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (user.isOnlineNow) ...[
              const SizedBox(width: 8),
              const OnlineDot(size: 11, borderColor: Colors.black26),
            ],
            const SizedBox(width: 7),
            GenderIcon(gender: user.gender, size: 20, onDark: true),
            if (user.hasVerificationBadge) ...[
              const SizedBox(width: 6),
              const Icon(Icons.verified_rounded,
                  color: Color(0xFF4FC3F7), size: 19),
            ],
            if (user.avatarModerated) ...[
              const SizedBox(width: 5),
              const Tooltip(
                message: 'Фото проверено компьютерным зрением',
                child: Icon(Icons.gpp_good_rounded,
                    color: Color(0xFF2EE6A1), size: 17),
              ),
            ],
            if (user.isPro) ...[
              const SizedBox(width: 6),
              const _TierBadge(label: 'PRO', color: Color(0xFFFFC042)),
            ] else if (user.isPlus) ...[
              const SizedBox(width: 6),
              const _TierBadge(label: 'PLUS', color: Color(0xFF8E7BFF)),
            ],
          ],
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (user.city != null && user.city!.isNotEmpty)
              _GlassChip(icon: Icons.location_on_rounded, label: user.city!),
          ],
        ),
        if (user.about != null && user.about!.trim().isNotEmpty) ...[
          const SizedBox(height: 9),
          Text(
            user.about!.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              height: 1.35,
              shadows: [Shadow(color: Color(0x66000000), blurRadius: 6)],
            ),
          ),
        ],
        if (albums.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final a in albums.take(3))
                _GlassChip(
                  icon: Icons.music_note_rounded,
                  label: a.name.isNotEmpty ? a.name : a.artist,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Полупрозрачный «стеклянный» чип поверх фото.
/// Бейдж уровня подписки (PRO / PLUS) рядом с именем.
class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
        boxShadow: [
          BoxShadow(color: color.withOpacity(0.5), blurRadius: 6),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.38),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
