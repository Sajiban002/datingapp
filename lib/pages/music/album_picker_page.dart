
import 'dart:async';

import 'package:dating_app/config/lastfm_config.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/lastfm_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AlbumPickerPage extends StatefulWidget {
  const AlbumPickerPage({super.key, this.alreadyAdded = const []});

  final List<FavoriteAlbum> alreadyAdded;

  @override
  State<AlbumPickerPage> createState() => _AlbumPickerPageState();
}

class _AlbumPickerPageState extends State<AlbumPickerPage> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  bool _loading = false;
  List<FavoriteAlbum> _results = [];
  String _lastQuery = '';

  @override
  void dispose() {
    _ctrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(v));
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) {
      setState(() {
        _results = [];
        _lastQuery = '';
      });
      return;
    }
    setState(() {
      _loading = true;
      _lastQuery = query;
    });
    final results = await LastfmService.search(query);
    if (!mounted || query != _lastQuery) return;
    setState(() {
      _loading = false;
      _results = results;
    });
  }

  bool _isAdded(FavoriteAlbum a) =>
      widget.alreadyAdded.any((x) => x.key == a.key);

  void _pick(FavoriteAlbum a) {
    if (_isAdded(a)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Этот альбом уже в твоём списке'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 1),
      ));
      return;
    }
    Navigator.pop(context, a);
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).dividerColor;
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: const Text('Добавить альбом'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: dividerColor),
        ),
      ),
      body: Column(
        children: [
          _buildSearchField(),
          if (!LastfmConfig.hasKey) _buildKeyHint(),
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withOpacity(0.45);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: TextField(
        controller: _ctrl,
        onChanged: _onChanged,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onSubmitted: _search,
        decoration: InputDecoration(
          hintText: 'Альбом или исполнитель',
          prefixIcon: Icon(Icons.search_rounded,
              color: muted, size: 22),
          suffixIcon: _ctrl.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _ctrl.clear();
                    _search('');
                    setState(() {});
                  },
                ),
          filled: true,
          fillColor: scheme.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 14),
        ),
      ),
    );
  }

  Widget _buildKeyHint() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Пока работает демо-режим. Чтобы искать реальные альбомы, '
              'вставь API-ключ Last.fm в файл lib/config/lastfm_config.dart.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResults() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brand),
      );
    }
    if (_lastQuery.isEmpty) {
      return _buildIntro();
    }
    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Ничего не нашлось по «$_lastQuery»',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
              fontSize: 14,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 20),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final a = _results[i];
        final added = _isAdded(a);
        return _AlbumTile(album: a, added: added, onTap: () => _pick(a));
      },
    );
  }

  Widget _buildIntro() {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_outlined, size: 56, color: muted),
            const SizedBox(height: 12),
            Text(
              'Твой плейлист — лицо профиля',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Найди альбомы и исполнителей, которых ты залипаешь. '
              'Это видят все, кто смотрит твой профиль.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: secondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({
    required this.album,
    required this.added,
    required this.onTap,
  });

  final FavoriteAlbum album;
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dividerColor),
          ),
          child: Row(
            children: [
              _Cover(url: album.imageUrl, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      album.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                added
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                color: added ? AppColors.success : secondary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.size});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null || url!.isEmpty
            ? Container(
                color: AppColors.surfaceAlt,
                alignment: Alignment.center,
                child: const Icon(Icons.album_outlined,
                    color: AppColors.textMuted, size: 22),
              )
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppColors.surfaceAlt,
                  alignment: Alignment.center,
                  child: const Icon(Icons.album_outlined,
                      color: AppColors.textMuted, size: 22),
                ),
                loadingBuilder: (ctx, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    color: AppColors.surfaceAlt,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.brand,
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
