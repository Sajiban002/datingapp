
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
      heightFactor: 0.62,
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: scheme.onSurface.withOpacity(0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
                const Spacer(),
                Text(
                  'Noto Emoji',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurface.withOpacity(0.4),
                  ),
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tab,
            isScrollable: true,
            indicatorSize: TabBarIndicatorSize.label,
            indicatorColor: scheme.primary,
            labelColor: scheme.onSurface,
            unselectedLabelColor: scheme.onSurface.withOpacity(0.5),
            tabs: [
              for (final p in stickerCatalog)
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(p.emoji, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 6),
                      Text(p.title,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
          const Divider(height: 1),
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
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegate4X(),
      itemCount: pack.items.length,
      itemBuilder: (ctx, i) {
        final s = pack.items[i];
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.pop(context, s.url),
          child: Padding(
            padding: const EdgeInsets.all(6),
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
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: 1,
        );
}
