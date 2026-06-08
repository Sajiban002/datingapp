import 'package:dating_app/models/album_layout.dart';
import 'package:flutter/material.dart';

/// Только-чтение: показывает фотоальбом упакованной «сеткой-конструктором».
///
/// Обычные фото (1×1) выглядят привычной сеткой 3-в-ряд; крупные плитки (2×2,
/// 3×3 и т.п.) растягиваются на несколько ячеек. По умолчанию тап открывает
/// полноэкранный просмотр; поведение можно переопределить через [onTapIndex].
class AlbumGridView extends StatelessWidget {
  const AlbumGridView({
    super.key,
    required this.tiles,
    this.columns = kAlbumColumns,
    this.gap = 8,
    this.radius = 14,
    this.onTapIndex,
    this.onLongPressIndex,
    this.enableViewer = true,
  });

  final List<AlbumTile> tiles;
  final int columns;
  final double gap;
  final double radius;

  /// Переопределяет встроенный просмотрщик.
  final void Function(int index)? onTapIndex;
  final void Function(int index)? onLongPressIndex;
  final bool enableViewer;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    final packed = AlbumLayout.pack(tiles, columns: columns);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cell = (width - gap * (columns - 1)) / columns;
        final rows = packed.rows;
        final height = rows > 0 ? rows * cell + (rows - 1) * gap : cell;

        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              for (final p in packed.tiles)
                Positioned(
                  left: p.col * (cell + gap),
                  top: p.row * (cell + gap),
                  width: p.tile.w * cell + (p.tile.w - 1) * gap,
                  height: p.tile.h * cell + (p.tile.h - 1) * gap,
                  child: _GridPhoto(
                    tile: p.tile,
                    radius: radius,
                    onTap: () {
                      if (onTapIndex != null) {
                        onTapIndex!(p.index);
                      } else if (enableViewer) {
                        _openViewer(context, p.index);
                      }
                    },
                    onLongPress: onLongPressIndex == null
                        ? null
                        : () => onLongPressIndex!(p.index),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _openViewer(BuildContext context, int startIndex) {
    final urls = tiles.map((t) => t.url).toList();
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.92),
      builder: (_) => _AlbumViewer(urls: urls, startIndex: startIndex),
    );
  }
}

class _GridPhoto extends StatelessWidget {
  const _GridPhoto({
    required this.tile,
    required this.radius,
    required this.onTap,
    this.onLongPress,
  });

  final AlbumTile tile;
  final double radius;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              tile.url,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(color: scheme.surfaceContainerHighest);
              },
              errorBuilder: (_, __, ___) => Container(
                color: scheme.surfaceContainerHighest,
                child: Icon(Icons.broken_image_rounded,
                    color: scheme.onSurface.withOpacity(0.3)),
              ),
            ),
            if (tile.isGif)
              const Positioned(top: 6, left: 6, child: _GifBadge()),
          ],
        ),
      ),
    );
  }
}

class _GifBadge extends StatelessWidget {
  const _GifBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'GIF',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Полноэкранный листаемый просмотрщик альбома.
class _AlbumViewer extends StatelessWidget {
  const _AlbumViewer({required this.urls, required this.startIndex});

  final List<String> urls;
  final int startIndex;

  @override
  Widget build(BuildContext context) {
    final controller = PageController(initialPage: startIndex);
    return Stack(
      children: [
        PageView.builder(
          controller: controller,
          itemCount: urls.length,
          itemBuilder: (_, i) => Center(
            child: InteractiveViewer(
              child: Image.network(urls[i], fit: BoxFit.contain),
            ),
          ),
        ),
        Positioned(
          top: 40,
          right: 16,
          child: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ],
    );
  }
}
