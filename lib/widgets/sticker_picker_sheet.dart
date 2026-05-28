
import 'package:dating_app/data/sticker_catalog.dart';
import 'package:flutter/material.dart';

Future<String?> showStickerPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    isScrollControlled: true,
    builder: (_) => const _StickerPickerSheet(),
  );
}

class _StickerPickerSheet extends StatefulWidget {
  const _StickerPickerSheet();

  @override
  State<_StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<_StickerPickerSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tab =
      TabController(length: stickerCatalog.length, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FractionallySizedBox(
      heightFactor: 0.58,
      child: Column(
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 6),
            decoration: BoxDecoration(
              color: scheme.onSurface.withOpacity(0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Row(
              children: [
                Text(
                  'Стикеры',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 38,
            child: TabBar(
              controller: _tab,
              isScrollable: true,
              padding: EdgeInsets.zero,
              tabAlignment: TabAlignment.start,
              labelPadding:
                  const EdgeInsets.only(right: 18, top: 0, bottom: 0),
              indicatorSize: TabBarIndicatorSize.label,
              indicatorColor: scheme.primary,
              indicatorWeight: 2,
              labelColor: scheme.onSurface,
              unselectedLabelColor: scheme.onSurface.withOpacity(0.5),
              tabs: [
                for (final p in stickerCatalog)
                  Tab(
                    height: 36,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(p.emoji, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 5),
                        Text(p.title,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.onSurface.withOpacity(0.06)),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                for (final p in stickerCatalog) _StickerGrid(pack: p),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StickerGrid extends StatelessWidget {
  const _StickerGrid({required this.pack});
  final StickerPack pack;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
        8,
        6,
        8,
        MediaQuery.of(context).padding.bottom + 6,
      ),
      gridDelegate: const SliverGridDelegate4X(),
      itemCount: pack.items.length,
      itemBuilder: (ctx, i) {
        final s = pack.items[i];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(context, s.url),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Image.network(
              s.previewUrl,
              fit: BoxFit.contain,
              semanticLabel: s.label,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.broken_image_outlined,
                size: 24,
                color: Colors.grey,
              ),
            ),
          ),
        );
      },
    );
  }
}

class SliverGridDelegate4X extends SliverGridDelegateWithFixedCrossAxisCount {
  const SliverGridDelegate4X()
      : super(
          crossAxisCount: 4,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 1,
        );
}
