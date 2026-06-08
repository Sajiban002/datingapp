import 'package:dating_app/models/album_layout.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Конструктор фотоальбома — «как в популярных приложениях».
///
/// Возможности:
///  • перетаскивание плиток для свободной перестановки (long-press → drag);
///  • смена размера плитки: 1×1, 2×1, 1×2, 2×2 (большое), 3×3 (во всю ширину);
///  • добавление фото и GIF (GIF — только Pro), удаление;
///  • плавная анимированная переупаковка сетки.
///
/// Логика загрузки/модерации остаётся снаружи и передаётся колбэками, чтобы
/// конструктор оставался чистым UI-компонентом.
class AlbumGridEditorPage extends StatefulWidget {
  const AlbumGridEditorPage({
    super.key,
    required this.initialTiles,
    required this.entitlements,
    required this.onPickPhoto,
    required this.onPickGif,
    required this.onSave,
  });

  final List<AlbumTile> initialTiles;
  final Entitlements entitlements;

  /// Возвращает URL загруженного фото (или null, если отменили).
  final Future<String?> Function() onPickPhoto;

  /// Возвращает URL загруженного GIF (или null).
  final Future<String?> Function() onPickGif;

  /// Сохранение итоговой раскладки. Родитель сам удаляет из хранилища
  /// фото, которых больше нет.
  final Future<void> Function(List<AlbumTile> tiles) onSave;

  @override
  State<AlbumGridEditorPage> createState() => _AlbumGridEditorPageState();
}

class _AlbumGridEditorPageState extends State<AlbumGridEditorPage> {
  static const int _columns = kAlbumColumns;
  static const double _gap = 8;

  late final List<AlbumTile> _tiles = List.of(widget.initialTiles);
  bool _dirty = false;
  bool _saving = false;
  bool _busy = false;
  int? _draggingIndex;

  // Состояние «растягивания» плитки за угловую ручку. Размер считаем
  // относительно: смещение пальца в ячейках прибавляется к размеру плитки на
  // момент старта — поэтому растягивание работает в любом месте сетки,
  // включая правый край.
  final GlobalKey _gridKey = GlobalKey();
  int? _resizingIndex;
  Offset _resizeStartLocal = Offset.zero;
  int _resizeStartW = 1;
  int _resizeStartH = 1;
  double _resizeCell = 0;

  int get _maxPhotos => widget.entitlements.maxAlbumPhotos;

  void _markDirty() => _dirty = true;

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Выйти без сохранения?'),
        content: const Text('Изменения раскладки не будут сохранены.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Остаться'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _moveTile(int from, int to) {
    if (from == to) return;
    setState(() {
      final t = _tiles.removeAt(from);
      var dest = to;
      if (from < to) dest -= 1;
      dest = dest.clamp(0, _tiles.length);
      _tiles.insert(dest, t);
      _markDirty();
    });
    HapticFeedback.selectionClick();
  }

  // ── Растягивание плитки за угловую ручку ───────────────────────────────
  void _startResize(int index, Offset globalPosition) {
    if (index < 0 || index >= _tiles.length) return;
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final cell = (box.size.width - _gap * (_columns - 1)) / _columns;
    final tile = _tiles[index];
    setState(() {
      _resizingIndex = index;
      _resizeCell = cell;
      _resizeStartLocal = box.globalToLocal(globalPosition);
      _resizeStartW = tile.w;
      _resizeStartH = tile.h;
    });
    HapticFeedback.selectionClick();
  }

  void _updateResize(Offset globalPosition) {
    final index = _resizingIndex;
    if (index == null || index >= _tiles.length) return;
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final cellSpan = _resizeCell + _gap;
    if (cellSpan <= 0) return;
    final local = box.globalToLocal(globalPosition);
    final dw = ((local.dx - _resizeStartLocal.dx) / cellSpan).round();
    final dh = ((local.dy - _resizeStartLocal.dy) / cellSpan).round();
    final w = (_resizeStartW + dw).clamp(1, _columns);
    final h = (_resizeStartH + dh).clamp(1, 3);
    final cur = _tiles[index];
    if (cur.w != w || cur.h != h) {
      setState(() {
        _tiles[index] = cur.copyWith(w: w, h: h);
        _markDirty();
      });
      HapticFeedback.selectionClick();
    }
  }

  void _endResize() {
    if (_resizingIndex != null) {
      setState(() => _resizingIndex = null);
    }
  }

  Future<void> _openSizeSheet(int index) async {
    if (index < 0 || index >= _tiles.length) return;
    final tile = _tiles[index];
    final scheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Размер плитки',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final s in AlbumTileSize.values)
                      _SizeOption(
                        size: s,
                        selected: tile.w == s.w && tile.h == s.h,
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _tiles[index] = tile.withSize(s);
                            _markDirty();
                          });
                          HapticFeedback.selectionClick();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.error),
                  title: const Text('Удалить фото',
                      style: TextStyle(color: AppColors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _tiles.removeAt(index);
                      _markDirty();
                    });
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _addPhoto() async {
    if (_busy) return;
    if (_tiles.length >= _maxPhotos) {
      _toast('Достигнут лимит: $_maxPhotos фото');
      return;
    }
    setState(() => _busy = true);
    try {
      final url = await widget.onPickPhoto();
      if (url != null && url.isNotEmpty) {
        setState(() {
          _tiles.add(AlbumTile(url: url));
          _markDirty();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addGif() async {
    if (_busy) return;
    if (_tiles.length >= _maxPhotos) {
      _toast('Достигнут лимит: $_maxPhotos фото');
      return;
    }
    setState(() => _busy = true);
    try {
      final url = await widget.onPickGif();
      if (url != null && url.isNotEmpty) {
        setState(() {
          _tiles.add(AlbumTile(url: url, isGif: true));
          _markDirty();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(_tiles);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _toast('Не удалось сохранить: $e');
      }
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canGif = widget.entitlements.canUseGifs;

    return Scaffold(
      backgroundColor: scheme.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () async {
            if (await _confirmDiscard() && mounted) Navigator.pop(context);
          },
        ),
        title: const Text('Конструктор альбома'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: (_dirty && !_saving) ? _save : null,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
              label: const Text('Готово'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          _Hint(),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${_tiles.length} / $_maxPhotos фото',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface.withOpacity(0.6))),
              _TierPill(tier: widget.entitlements.tier),
            ],
          ),
          const SizedBox(height: 12),
          if (_tiles.isEmpty)
            _EmptyState(onAdd: _addPhoto)
          else
            _buildGrid(),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _AddButton(
                  icon: Icons.add_photo_alternate_outlined,
                  label: 'Добавить фото',
                  busy: _busy,
                  onTap: _addPhoto,
                ),
              ),
              if (canGif) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _AddButton(
                    icon: Icons.gif_box_outlined,
                    label: 'Добавить GIF',
                    busy: _busy,
                    onTap: _addGif,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cell = (width - _gap * (_columns - 1)) / _columns;
        final packed = AlbumLayout.pack(_tiles, columns: _columns);
        final rows = packed.rows;
        final height = rows > 0 ? rows * cell + (rows - 1) * _gap : cell;

        return SizedBox(
          key: _gridKey,
          width: width,
          height: height,
          child: Stack(
            children: [
              for (final p in packed.tiles)
                AnimatedPositioned(
                  key: ValueKey(p.tile.url),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  left: p.col * (cell + _gap),
                  top: p.row * (cell + _gap),
                  width: p.tile.w * cell + (p.tile.w - 1) * _gap,
                  height: p.tile.h * cell + (p.tile.h - 1) * _gap,
                  child: _EditorTile(
                    tile: p.tile,
                    index: p.index,
                    tileWidth: p.tile.w * cell + (p.tile.w - 1) * _gap,
                    tileHeight: p.tile.h * cell + (p.tile.h - 1) * _gap,
                    dimmed: _draggingIndex != null && _draggingIndex != p.index,
                    onTap: () => _openSizeSheet(p.index),
                    onReorder: (from) => _moveTile(from, p.index),
                    onDragStart: () {
                      HapticFeedback.selectionClick();
                      setState(() => _draggingIndex = p.index);
                    },
                    onDragEnd: () => setState(() => _draggingIndex = null),
                    resizing: _resizingIndex == p.index,
                    onResizeStart: (g) => _startResize(p.index, g),
                    onResizeUpdate: _updateResize,
                    onResizeEnd: _endResize,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EditorTile extends StatelessWidget {
  const _EditorTile({
    required this.tile,
    required this.index,
    required this.tileWidth,
    required this.tileHeight,
    required this.dimmed,
    required this.resizing,
    required this.onTap,
    required this.onReorder,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onResizeStart,
    required this.onResizeUpdate,
    required this.onResizeEnd,
  });

  final AlbumTile tile;
  final int index;
  final double tileWidth;
  final double tileHeight;
  final bool dimmed;
  final bool resizing;
  final VoidCallback onTap;
  final void Function(int from) onReorder;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final void Function(Offset globalPosition) onResizeStart;
  final void Function(Offset globalPosition) onResizeUpdate;
  final VoidCallback onResizeEnd;

  @override
  Widget build(BuildContext context) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != index,
      onAcceptWithDetails: (d) => onReorder(d.data),
      builder: (context, candidate, rejected) {
        final hover = candidate.isNotEmpty;
        return Stack(
          children: [
            // Тело плитки: тап — размер, long-press — перестановка.
            Positioned.fill(
              child: LongPressDraggable<int>(
                data: index,
                onDragStarted: onDragStart,
                onDragEnd: (_) => onDragEnd(),
                onDraggableCanceled: (_, __) => onDragEnd(),
                feedback: Material(
                  color: Colors.transparent,
                  child: SizedBox(
                    width: tileWidth,
                    height: tileHeight,
                    child: Opacity(
                      opacity: 0.94,
                      child: _TileVisual(tile: tile, lifted: true),
                    ),
                  ),
                ),
                childWhenDragging: _Placeholder(),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: dimmed ? 0.55 : 1,
                  child: GestureDetector(
                    onTap: onTap,
                    child: _TileVisual(tile: tile, highlight: hover || resizing),
                  ),
                ),
              ),
            ),
            // Угловая ручка: тянешь — плитка растягивается по сетке.
            Positioned(
              right: 0,
              bottom: 0,
              child: _ResizeHandle(
                active: resizing,
                onPanStart: (d) => onResizeStart(d.globalPosition),
                onPanUpdate: (d) => onResizeUpdate(d.globalPosition),
                onPanEnd: (_) => onResizeEnd(),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Угловая ручка для «растягивания» плитки пальцем. Это отдельный оверлей
/// поверх плитки (HitTestBehavior.opaque), поэтому жест ресайза не конфликтует
/// с перетаскиванием-перестановкой тела плитки.
class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({
    required this.active,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
  });

  final bool active;
  final void Function(DragStartDetails) onPanStart;
  final void Function(DragUpdateDetails) onPanUpdate;
  final void Function(DragEndDetails) onPanEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onPanStart,
      onPanUpdate: onPanUpdate,
      onPanEnd: onPanEnd,
      child: Padding(
        // Запас по краям — удобная зона захвата у самого угла.
        padding: const EdgeInsets.all(7),
        child: AnimatedScale(
          duration: const Duration(milliseconds: 150),
          scale: active ? 1.18 : 1,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.open_in_full_rounded,
                size: 13, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _TileVisual extends StatelessWidget {
  const _TileVisual({
    required this.tile,
    this.highlight = false,
    this.lifted = false,
  });

  final AlbumTile tile;
  final bool highlight;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? scheme.primary : Colors.transparent,
          width: 2.5,
        ),
        boxShadow: lifted
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(0.28),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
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
            // Лёгкое затемнение снизу под бейджи.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x55000000)],
                  stops: [0.62, 1.0],
                ),
              ),
            ),
            if (tile.isGif)
              Positioned(
                top: 6,
                left: 6,
                child: _Chip(label: 'GIF'),
              ),
            // Текущий размер плитки (в ячейках).
            Positioned(
              top: 6,
              right: 6,
              child: _Chip(label: '${tile.w}×${tile.h}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: scheme.primary.withOpacity(0.4),
          width: 2,
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Вариант размера в нижнем листе — мини-глиф 3×3 + подпись.
class _SizeOption extends StatelessWidget {
  const _SizeOption({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final AlbumTileSize size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 96,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withOpacity(0.10)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            _SizeGlyph(size: size, color: scheme.primary),
            const SizedBox(height: 8),
            Text(size.label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface)),
          ],
        ),
      ),
    );
  }
}

/// Рисует 3×3 решётку, подсвечивая ячейки, которые займёт плитка.
class _SizeGlyph extends StatelessWidget {
  const _SizeGlyph({required this.size, required this.color});
  final AlbumTileSize size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const dim = 36.0;
    const cells = 3;
    const gap = 3.0;
    const unit = (dim - gap * (cells - 1)) / cells;
    return SizedBox(
      width: dim,
      height: dim,
      child: Stack(
        children: [
          for (var r = 0; r < cells; r++)
            for (var c = 0; c < cells; c++)
              Positioned(
                left: c * (unit + gap),
                top: r * (unit + gap),
                width: unit,
                height: unit,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          Positioned(
            left: 0,
            top: 0,
            width: size.w * unit + (size.w - 1) * gap,
            height: size.h * unit + (size.h - 1) * gap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 20, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Зажмите и перетащите фото, чтобы переставить. Тяните за уголок '
              '(круглую ручку), чтобы растянуть плитку — 2×2 и 3×3 делают фото '
              'крупнее. Или нажмите на фото и выберите размер.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: scheme.onSurface.withOpacity(0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.icon,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: scheme.onSurface.withOpacity(0.75)),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface.withOpacity(0.85))),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onAdd,
      child: Container(
        height: 160,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate_outlined,
                size: 34, color: scheme.onSurface.withOpacity(0.4)),
            const SizedBox(height: 8),
            Text('Добавьте первое фото',
                style: TextStyle(
                    fontSize: 14, color: scheme.onSurface.withOpacity(0.6))),
          ],
        ),
      ),
    );
  }
}

class _TierPill extends StatelessWidget {
  const _TierPill({required this.tier});
  final SubscriptionTier tier;

  @override
  Widget build(BuildContext context) {
    final isPro = tier == SubscriptionTier.pro;
    final color = isPro ? const Color(0xFFFFC042) : const Color(0xFF8E7BFF);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(
        isPro ? 'PRO' : 'PLUS',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
