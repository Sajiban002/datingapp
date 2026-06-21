import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/widgets/profile_card.dart';
import 'package:flutter/material.dart';

/// Вкладка «Карточка»: крупно показывает карточку пользователя — ровно так,
/// как её видят другие в ленте свайпа.
///
/// В своём профиле ([editable] = true) под карточкой появляются кнопки смены
/// обложки и установки GIF (для PRO/PLUS). При просмотре чужого профиля —
/// только сама карточка.
class ProfileCardTab extends StatelessWidget {
  const ProfileCardTab({
    super.key,
    required this.user,
    this.editable = false,
    this.busy = false,
    this.canUseGif = false,
    this.onChangeCover,
    this.onSetGif,
    this.onReset,
  });

  final UserModel user;
  final bool editable;
  final bool busy;

  /// Доступен ли пользователю GIF (PRO/PLUS). Иначе на кнопке — бейдж PRO.
  final bool canUseGif;

  final VoidCallback? onChangeCover;
  final VoidCallback? onSetGif;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 80),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProfileCard(user: user, enableTap: false),
                  if (busy)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        color: Colors.black.withOpacity(0.4),
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(
                            color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (editable)
          ..._buildEditor(context, scheme)
        else
          Center(
            child: Text(
              'Так карточку видят другие в ленте.',
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurface.withOpacity(0.55),
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildEditor(BuildContext context, ColorScheme scheme) {
    return [
      Text(
        'Это ваша карточка — её видят другие в ленте. По умолчанию на ней '
        'стоит аватар, но обложку можно заменить своим фото или GIF.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          height: 1.45,
          color: scheme.onSurface.withOpacity(0.6),
        ),
      ),
      const SizedBox(height: 18),
      SizedBox(
        height: 50,
        child: FilledButton.icon(
          onPressed: busy ? null : onChangeCover,
          icon: const Icon(Icons.image_outlined, size: 20),
          label: const Text('Сменить обложку'),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 50,
        child: OutlinedButton(
          onPressed: busy ? null : onSetGif,
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.onSurface,
            side: BorderSide(color: Theme.of(context).dividerColor),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.gif_box_rounded,
                  size: 22, color: Color(0xFFFFA000)),
              const SizedBox(width: 8),
              const Text('Поставить GIF'),
              if (!canUseGif) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [Color(0xFFFFC042), Color(0xFFFF8A3D)]),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Text(
                    'PRO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (user.hasCustomCard) ...[
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: busy ? null : onReset,
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('Вернуть аватар'),
          style: TextButton.styleFrom(
              foregroundColor: scheme.onSurface.withOpacity(0.7)),
        ),
      ],
    ];
  }
}
