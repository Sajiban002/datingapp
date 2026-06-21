import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:dating_app/widgets/online_dot.dart';
import 'package:flutter/material.dart';

/// Карточка пользователя — единый «как в популярных приложениях» вид,
/// который используется и в ленте свайпа, и на вкладке «Карточка».
///
/// Крупная обложка (кастомная картинка/GIF, иначе аватар) + мягкий градиент
/// снизу + имя/возраст + статус PRO/PLUS + аккуратное превью фотоальбома:
/// три фото чётко, остальное — размытым тизером. Без лишнего шума.
class ProfileCard extends StatelessWidget {
  final UserModel user;
  final bool isLocalImage;

  /// Реагирует ли карточка на нажатие. На вкладке «Карточка» — статична.
  final bool enableTap;

  /// Кастомный обработчик нажатия. По умолчанию открывает профиль.
  final VoidCallback? onTap;

  /// Показывать превью фотоальбома (3 фото + «+N»).
  final bool showAlbum;

  /// Показывать превью любимых альбомов музыки (3 обложки + «+N»).
  final bool showMusic;

  /// Показывать @username под именем. Включаем только в ленте и только у
  /// PRO/Plus-подписчиков.
  final bool showHandle;

  const ProfileCard({
    Key? key,
    required this.user,
    this.isLocalImage = false,
    this.enableTap = true,
    this.onTap,
    this.showAlbum = true,
    this.showMusic = true,
    this.showHandle = false,
  }) : super(key: key);

  static const double _radius = 28;

  /// Фото альбома для превью — без дубля обложки/аватарки.
  List<String> get _albumPreview {
    final album = user.photoAlbum ?? const <String>[];
    final exclude = <String?>{user.avatarUrl, user.cardImageUrl};
    return album
        .where((u) => u.isNotEmpty && !exclude.contains(u))
        .toList(growable: false);
  }

  /// Любимые альбомы с обложкой — для музыкального превью.
  List<FavoriteAlbum> get _musicPreview {
    final albums = user.favoriteAlbums ?? const <FavoriteAlbum>[];
    return albums
        .where((a) => (a.imageUrl ?? '').isNotEmpty)
        .toList(growable: false);
  }

  /// @username — показываем только для PRO/Plus и только если он задан.
  String? get _handle {
    if (!user.isPlus) return null;
    final u = user.username;
    if (u == null || u.isEmpty) return null;
    return '@$u';
  }

  @override
  Widget build(BuildContext context) {
    final card = Container(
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
            // Непрозрачная подложка — карточка никогда не «чёрная».
            const ColoredBox(color: AppColors.surfaceAlt),
            _buildMainImage(),
            _buildOverlay(),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: _buildUserInfo(context),
            ),
          ],
        ),
      ),
    );

    if (!enableTap) return card;
    return GestureDetector(
      onTap: onTap ??
          () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => UserInfoPage(user: user)),
              ),
      child: card,
    );
  }

  Widget _buildMainImage() {
    // Обложка карточки: кастомная картинка/GIF, иначе аватар. GIF
    // воспроизводится автоматически (Image.network анимирует .gif).
    final String? imageUrl = user.cardCover;

    if (imageUrl == null || imageUrl.isEmpty) {
      return _noPhotoFallback();
    }

    if (isLocalImage) {
      return Image.asset(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _noPhotoFallback(),
      );
    }

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const ColoredBox(
          color: AppColors.surfaceAlt,
          child: Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          ),
        );
      },
      errorBuilder: (_, __, ___) => _noPhotoFallback(),
    );
  }

  /// Аккуратная заглушка, когда фото нет: мягкий фирменный градиент с крупным
  /// инициалом. Имя/альбом рисуются поверх.
  Widget _noPhotoFallback() {
    final name = user.name?.trim() ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF7A8E), Color(0xFFF54E5E)],
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: 132,
            fontWeight: FontWeight.w800,
            color: Colors.white.withOpacity(0.92),
          ),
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
              Color(0xD9000000),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.42, 0.66, 1.0],
          ),
        ),
      ),
    );
  }

  Widget _buildUserInfo(BuildContext context) {
    final album = _albumPreview;
    final music = _musicPreview;
    final handle = _handle;
    // Фото показываем, только если есть НОВЫЕ фото помимо обложки/аватара
    // (_albumPreview уже исключает их). Музыка — если есть обложки альбомов.
    final photoStrip = (showAlbum && album.isNotEmpty)
        ? _AlbumStrip(urls: album, isLocal: isLocalImage)
        : null;
    final musicStrip =
        (showMusic && music.isNotEmpty) ? _MusicStrip(albums: music) : null;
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
            // Статус подписки — только для PRO/PLUS; у обычных пусто.
            if (user.isPro) ...[
              const SizedBox(width: 6),
              const _TierBadge(label: 'PRO', color: Color(0xFFFFC042)),
            ] else if (user.isPlus) ...[
              const SizedBox(width: 6),
              const _TierBadge(label: 'PLUS', color: Color(0xFF8E7BFF)),
            ],
          ],
        ),
        // @username — под именем, только у PRO/Plus и только в ленте.
        if (showHandle && handle != null) ...[
          const SizedBox(height: 4),
          Text(
            handle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withOpacity(0.88),
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
            ),
          ),
        ],
        // Фотоальбом и музыка чередуются плавным переходом: сначала фото,
        // затем кроссфейд к музыке (если есть и то, и другое).
        if (photoStrip != null || musicStrip != null) ...[
          const SizedBox(height: 12),
          _AlternatingStrips(photo: photoStrip, music: musicStrip),
        ],
      ],
    );
  }
}

/// Чередует превью фотоальбома и музыки плавным кроссфейдом со сдвигом.
/// Если задано только одно — показывает его статично, без анимации.
class _AlternatingStrips extends StatefulWidget {
  const _AlternatingStrips({this.photo, this.music});

  final Widget? photo;
  final Widget? music;

  @override
  State<_AlternatingStrips> createState() => _AlternatingStripsState();
}

class _AlternatingStripsState extends State<_AlternatingStrips> {
  Timer? _timer;
  bool _showMusic = false;

  bool get _canAlternate => widget.photo != null && widget.music != null;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(covariant _AlternatingStrips old) {
    super.didUpdateWidget(old);
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (_canAlternate) {
      _timer = Timer.periodic(const Duration(milliseconds: 3800), (_) {
        if (!mounted) return;
        setState(() => _showMusic = !_showMusic);
      });
    } else {
      _showMusic = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget? current;
    final String slot;
    if (_canAlternate) {
      current = _showMusic ? widget.music : widget.photo;
      slot = _showMusic ? 'music' : 'photo';
    } else {
      current = widget.photo ?? widget.music;
      slot = widget.photo != null ? 'photo' : 'music';
    }
    if (current == null) return const SizedBox.shrink();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (child, anim) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.22),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: KeyedSubtree(key: ValueKey(slot), child: current),
    );
  }
}

/// Горизонтальное превью фотоальбома: до трёх чётких миниатюр, а если фото
/// больше — четвёртая «размытая» плитка-тизер со счётчиком «+N».
class _AlbumStrip extends StatelessWidget {
  const _AlbumStrip({required this.urls, this.isLocal = false});

  final List<String> urls;
  final bool isLocal;

  static const double _tile = 60;
  static const int _maxClear = 3;

  @override
  Widget build(BuildContext context) {
    final clear = urls.take(_maxClear).toList();
    final remaining = urls.length - clear.length;
    final teaserUrl = remaining > 0 ? urls[_maxClear] : null;

    return SizedBox(
      height: _tile,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < clear.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _Thumb(url: clear[i], size: _tile, isLocal: isLocal),
          ],
          if (teaserUrl != null) ...[
            const SizedBox(width: 8),
            _BlurThumb(
              url: teaserUrl,
              size: _tile,
              isLocal: isLocal,
              extra: remaining,
            ),
          ],
        ],
      ),
    );
  }
}

Widget _thumbImage(String url, double size, bool isLocal) {
  return isLocal
      ? Image.asset(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _thumbFallback(size),
        )
      : Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => _thumbFallback(size),
        );
}

Widget _thumbFallback(double size) => Container(
      width: size,
      height: size,
      color: Colors.white.withOpacity(0.12),
      child: const Icon(Icons.image_rounded, color: Colors.white54, size: 20),
    );

BoxDecoration _thumbBorder() => BoxDecoration(
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: Colors.white.withOpacity(0.55), width: 1.5),
    );

class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.size, required this.isLocal});

  final String url;
  final double size;
  final bool isLocal;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: DecoratedBox(
        decoration: _thumbBorder(),
        child: _thumbImage(url, size, isLocal),
      ),
    );
  }
}

/// Размытая плитка-тизер: показывает следующее фото нечётко со счётчиком «+N».
class _BlurThumb extends StatelessWidget {
  const _BlurThumb({
    required this.url,
    required this.size,
    required this.isLocal,
    required this.extra,
  });

  final String url;
  final double size;
  final bool isLocal;
  final int extra;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: DecoratedBox(
        decoration: _thumbBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                child: _thumbImage(url, size, isLocal),
              ),
              Container(color: Colors.black.withOpacity(0.28)),
              Center(
                child: Text(
                  '+$extra',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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

/// Горизонтальное превью любимой музыки: до трёх обложек альбомов, дальше —
/// размытый «+N» со счётчиком. По стилю совпадает с фотоальбомом, но каждая
/// плитка помечена маленькой нотой.
class _MusicStrip extends StatelessWidget {
  const _MusicStrip({required this.albums});

  final List<FavoriteAlbum> albums;

  static const double _tile = 60;
  static const int _maxClear = 3;

  @override
  Widget build(BuildContext context) {
    final clear = albums.take(_maxClear).toList();
    final remaining = albums.length - clear.length;
    final teaser = remaining > 0 ? albums[_maxClear].imageUrl : null;

    return SizedBox(
      height: _tile,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < clear.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _MusicThumb(url: clear[i].imageUrl ?? '', size: _tile),
          ],
          if (teaser != null) ...[
            const SizedBox(width: 8),
            _BlurThumb(
              url: teaser,
              size: _tile,
              isLocal: false,
              extra: remaining,
            ),
          ],
        ],
      ),
    );
  }
}

/// Обложка музыкального альбома с маленькой меткой-нотой в углу.
class _MusicThumb extends StatelessWidget {
  const _MusicThumb({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: DecoratedBox(
        decoration: _thumbBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _thumbImage(url, size, false),
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.music_note_rounded,
                      size: 10, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
