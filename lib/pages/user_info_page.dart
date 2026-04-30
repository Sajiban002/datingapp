
import 'package:dating_app/models/friend_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/chat_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/widgets/report_user_sheet.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class UserInfoPage extends StatefulWidget {
  const UserInfoPage({super.key, required this.user});
  final UserModel user;

  @override
  State<UserInfoPage> createState() => _UserInfoPageState();
}

class _UserInfoPageState extends State<UserInfoPage> {
  final _pageController = PageController();
  int _photoIndex = 0;

  final _friendsSvc = FriendsService();
  final _firestoreSvc = FirestoreService();
  final _moderationSvc = ModerationService();

  FriendshipState _state = FriendshipState.none;
  bool _busy = false;

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  List<String> get _photos {
    final List<String> list = [];
    if (widget.user.avatarUrl?.isNotEmpty == true) {
      list.add(widget.user.avatarUrl!);
    }
    final album = widget.user.photoAlbum ?? [];
    for (final url in album) {
      if (!list.contains(url)) list.add(url);
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    if (_myUid.isEmpty) return;
    try {
      final s = await _friendsSvc.friendshipState(
        myUid: _myUid,
        otherUid: widget.user.uid,
      );
      if (!mounted) return;
      setState(() => _state = s);
    } catch (_) {}
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _addFriend() async {
    setState(() => _busy = true);
    try {
      final me = await _firestoreSvc.getUserProfile(_myUid);
      if (me == null) throw StateError('Профиль не найден');
      await _friendsSvc.sendRequest(me: me, toUid: widget.user.uid);
      if (!mounted) return;
      setState(() => _state = FriendshipState.outgoingPending);
      _toast('Заявка отправлена');
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelOutgoing() async {
    setState(() => _busy = true);
    try {
      await _friendsSvc.cancelOutgoing(
          myUid: _myUid, toUid: widget.user.uid);
      if (!mounted) return;
      setState(() => _state = FriendshipState.none);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptIncoming() async {
    setState(() => _busy = true);
    try {
      await _friendsSvc.acceptRequest(
          myUid: _myUid, fromUid: widget.user.uid);
      if (!mounted) return;
      setState(() => _state = FriendshipState.friends);
      _toast('Теперь вы друзья');
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeFriend() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Удалить из друзей?'),
        content: Text(
          '${widget.user.name ?? '@${widget.user.usernameLower ?? ''}'} больше не будет в вашем списке.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _friendsSvc.removeFriend(
          myUid: _myUid, otherUid: widget.user.uid);
      if (!mounted) return;
      setState(() => _state = FriendshipState.none);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openChat() async {
    try {
      final chatId = await _firestoreSvc.getOrCreateOneOnOneChat(
        myUid: _myUid,
        otherUid: widget.user.uid,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatId: chatId,
            otherUserId: widget.user.uid,
            otherUserName: widget.user.name ?? '',
            otherUserAvatar: widget.user.avatarUrl ?? '',
          ),
        ),
      );
    } catch (e) {
      _toast('Не удалось открыть чат', error: true);
    }
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? scheme.errorContainer : scheme.inverseSurface,
        content: Text(
          msg,
          style: TextStyle(
            color: error ? scheme.onErrorContainer : scheme.onInverseSurface,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final scheme = Theme.of(context).colorScheme;
    final about = user.about?.trim() ?? '';
    final username = user.username ?? user.usernameLower ?? '';

    return Scaffold(
      backgroundColor: scheme.surface,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 440,
            backgroundColor: scheme.surface,
            surfaceTintColor: scheme.surface,
            leading: _CircleIconButton(
              icon: Icons.arrow_back_rounded,
              onTap: () => Navigator.pop(context),
            ),
            actions: [
              _CircleIconButton(
                icon: Icons.more_horiz_rounded,
                onTap: _showActionsSheet,
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: _buildGallery(scheme),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(user, username, scheme),
                  const SizedBox(height: 16),
                  _buildActionRow(scheme),
                  if (about.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _sectionTitle('О себе', scheme),
                    const SizedBox(height: 8),
                    Text(
                      about,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                  if ((user.favoriteAlbums ?? []).isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _sectionTitle('Музыка', scheme),
                    const SizedBox(height: 10),
                    _buildMusicStrip(user.favoriteAlbums!, scheme),
                  ],
                  if (_photos.length > 1) ...[
                    const SizedBox(height: 24),
                    _sectionTitle('Фото', scheme),
                    const SizedBox(height: 10),
                    _buildPhotoGrid(scheme),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showActionsSheet() {
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_state == FriendshipState.friends) ...[
              ListTile(
                leading: Icon(Icons.chat_bubble_outline_rounded,
                    color: scheme.primary),
                title: const Text('Открыть чат'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openChat();
                },
              ),
              ListTile(
                leading: Icon(Icons.person_remove_alt_1_rounded,
                    color: scheme.error),
                title: Text('Удалить из друзей',
                    style: TextStyle(color: scheme.error)),
                onTap: () {
                  Navigator.pop(ctx);
                  _removeFriend();
                },
              ),
              Divider(height: 1, color: scheme.outline.withOpacity(0.2)),
            ],
            ListTile(
              leading: Icon(Icons.flag_outlined, color: scheme.error),
              title: const Text('Пожаловаться'),
              onTap: () {
                Navigator.pop(ctx);
                _reportUser();
              },
            ),
            ListTile(
              leading: Icon(Icons.block_rounded, color: scheme.error),
              title: Text('Заблокировать',
                  style: TextStyle(color: scheme.error)),
              onTap: () {
                Navigator.pop(ctx);
                _blockUser();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _blockUser() async {
    if (_myUid.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Заблокировать пользователя?'),
        content: Text(
          '${widget.user.name ?? 'Пользователь'} больше не сможет '
          'видеть вашу анкету и связываться с вами. '
          'Вы тоже не будете видеть его в ленте, поиске и чатах.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Заблокировать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _moderationSvc.blockUser(
        myUid: _myUid,
        otherUid: widget.user.uid,
      );
      if (!mounted) return;
      _toast('Пользователь заблокирован');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось заблокировать: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reportUser() async {
    if (_myUid.isEmpty) return;
    final reason = await showModalBottomSheet<ReportPick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const ReportUserSheet(),
    );
    if (reason == null || !mounted) return;
    try {
      await _moderationSvc.reportUser(
        reporterUid: _myUid,
        reportedUid: widget.user.uid,
        reason: reason.reason,
        comment: reason.comment,
      );
      if (!mounted) return;
      _toast('Жалоба отправлена. Спасибо!');
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось отправить жалобу: $e');
    }
  }

  Widget _sectionTitle(String text, ColorScheme scheme) => Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      );

  Widget _buildGallery(ColorScheme scheme) {
    if (_photos.isEmpty) {
      return Container(
        color: scheme.surfaceContainerHighest,
        child: Center(
          child: Icon(Icons.person_rounded,
              size: 96, color: scheme.onSurface.withOpacity(0.3)),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _pageController,
          itemCount: _photos.length,
          onPageChanged: (i) => setState(() => _photoIndex = i),
          itemBuilder: (_, i) => Image.network(
            _photos[i],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                Container(color: scheme.surfaceContainerHighest),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black.withOpacity(0.3),
              ],
              stops: const [0.6, 1.0],
            ),
          ),
        ),
        if (_photos.length > 1)
          Positioned(
            top: 16,
            left: 12,
            right: 12,
            child: Row(
              children: List.generate(_photos.length, (i) {
                final active = i == _photoIndex;
                return Expanded(
                  child: Container(
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white
                          : Colors.white.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }

  Widget _buildHeader(UserModel user, String username, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                user.nameAndAge,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            if (user.hasVerificationBadge)
              Icon(Icons.verified_rounded,
                  color: scheme.primary, size: 22),
          ],
        ),
        if (username.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.alternate_email_rounded,
                    size: 13, color: scheme.primary),
                const SizedBox(width: 4),
                Text(
                  username,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            if (user.city?.isNotEmpty == true) ...[
              Icon(Icons.location_on_outlined,
                  size: 16, color: scheme.onSurface.withOpacity(0.55)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  user.city!,
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurface.withOpacity(0.7),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 3,
                height: 3,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
            ],
            _VerificationBadge(isVerified: user.hasVerificationBadge),
          ],
        ),
      ],
    );
  }

  Widget _buildActionRow(ColorScheme scheme) {
    if (_state == FriendshipState.self) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        Expanded(child: _buildPrimaryAction(scheme)),
        const SizedBox(width: 10),
        _SecondaryButton(
          icon: Icons.chat_bubble_outline_rounded,
          onTap: _state == FriendshipState.friends ? _openChat : null,
        ),
      ],
    );
  }

  Widget _buildPrimaryAction(ColorScheme scheme) {
    if (_busy) {
      return ElevatedButton(
        onPressed: null,
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
              strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    switch (_state) {
      case FriendshipState.self:
        return const SizedBox.shrink();
      case FriendshipState.friends:
        return _PrimaryButton(
          icon: Icons.check_rounded,
          label: 'Друзья',
          colorBg: scheme.primary.withOpacity(0.12),
          colorFg: scheme.primary,
          onPressed: _showActionsSheet,
        );
      case FriendshipState.outgoingPending:
        return _PrimaryButton(
          icon: Icons.schedule_rounded,
          label: 'Отменить заявку',
          colorBg: scheme.surfaceContainerHighest,
          colorFg: scheme.onSurface,
          onPressed: _cancelOutgoing,
        );
      case FriendshipState.incomingPending:
        return _PrimaryButton(
          icon: Icons.person_add_alt_1_rounded,
          label: 'Принять заявку',
          colorBg: scheme.primary,
          colorFg: scheme.onPrimary,
          onPressed: _acceptIncoming,
        );
      case FriendshipState.none:
        return _PrimaryButton(
          icon: Icons.person_add_alt_1_rounded,
          label: 'Добавить в друзья',
          colorBg: scheme.primary,
          colorFg: scheme.onPrimary,
          onPressed: _addFriend,
        );
    }
  }

  Widget _buildPhotoGrid(ColorScheme scheme) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: _photos.length,
      itemBuilder: (_, i) => GestureDetector(
        onTap: () => _openViewer(i),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            _photos[i],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                Container(color: scheme.surfaceContainerHighest),
          ),
        ),
      ),
    );
  }

  Widget _buildMusicStrip(List<FavoriteAlbum> albums, ColorScheme scheme) {
    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: albums.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) =>
            _MusicStripTile(album: albums[i], scheme: scheme),
      ),
    );
  }

  void _openViewer(int startIndex) {
    final controller = PageController(initialPage: startIndex);
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.9),
      builder: (_) => Stack(
        children: [
          PageView.builder(
            controller: controller,
            itemCount: _photos.length,
            itemBuilder: (_, i) => Center(
              child: InteractiveViewer(
                child: Image.network(_photos[i], fit: BoxFit.contain),
              ),
            ),
          ),
          Positioned(
            top: 40,
            right: 16,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 28),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.icon,
    required this.label,
    required this.colorBg,
    required this.colorFg,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final Color colorBg;
  final Color colorFg;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: colorFg),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: colorFg,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: colorBg,
        foregroundColor: colorFg,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 50,
            height: 50,
            child: Icon(icon, color: scheme.onSurface, size: 22),
          ),
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: AppColors.textPrimary, size: 20),
          ),
        ),
      ),
    );
  }
}

class _MusicStripTile extends StatelessWidget {
  const _MusicStripTile({required this.album, required this.scheme});
  final FavoriteAlbum album;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 124,
              height: 124,
              child: album.imageUrl == null || album.imageUrl!.isEmpty
                  ? _fallback(album)
                  : Image.network(
                      album.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _fallback(album),
                      loadingBuilder: (_, child, progress) {
                        if (progress == null) return child;
                        return Container(
                          color: scheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          Text(
            album.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallback(FavoriteAlbum a) {
    final hash = a.artist.codeUnits.fold<int>(0, (p, c) => p + c);
    final palette = <List<Color>>[
      [const Color(0xFFFFE29F), const Color(0xFFFFA99F)],
      [const Color(0xFFB5FFFC), const Color(0xFF6A93FF)],
      [const Color(0xFFE0C3FC), const Color(0xFF8EC5FC)],
      [const Color(0xFFFBC2EB), const Color(0xFFA6C1EE)],
      [const Color(0xFFD4FC79), const Color(0xFF96E6A1)],
      [const Color(0xFFFFDEE9), const Color(0xFFB5FFFC)],
    ];
    final colors = palette[hash % palette.length];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.album_outlined,
          color: Colors.white, size: 36),
    );
  }
}

class _VerificationBadge extends StatelessWidget {
  const _VerificationBadge({required this.isVerified});
  final bool isVerified;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isVerified ? AppColors.success : scheme.onSurface.withOpacity(0.5);
    final label = isVerified ? 'Верифицирован' : 'Не верифицирован';
    final icon =
        isVerified ? Icons.verified_rounded : Icons.shield_outlined;
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
