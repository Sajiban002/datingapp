
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:flutter/material.dart';

class ProfileCard extends StatelessWidget {
  final UserModel user;
  final bool isLocalImage;

  const ProfileCard({
    Key? key,
    required this.user,
    this.isLocalImage = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => UserInfoPage(user: user),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildMainImage(),
              _buildOverlay(),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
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
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.transparent,
              Colors.black.withOpacity(0.15),
              Colors.black.withOpacity(0.70),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.45, 0.72, 1.0],
          ),
        ),
      ),
    );
  }

  Widget _buildUserInfo(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Name + age + gender + verification — one clean row
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                user.nameAndAge,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 7),
            GenderIcon(gender: user.gender, size: 20, onDark: true),
            if (user.hasVerificationBadge) ...[
              const SizedBox(width: 5),
              const Icon(Icons.verified_rounded,
                  color: Colors.white, size: 18),
            ],
            if (user.isOnline) ...[
              const SizedBox(width: 7),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: const Color(0xFF2EE6A1),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ],
          ],
        ),
        // City — subtle, compact
        if (user.city != null && user.city!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(children: [
            const Icon(Icons.location_on_rounded,
                color: Colors.white54, size: 13),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                user.city!,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ]),
        ],
        // About — single line, subtle
        if (user.about != null && user.about!.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(
            user.about!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13.5,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}
