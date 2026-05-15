import 'dart:async';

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
  final _firestoreSvc = FirestoreService();
  final _friendsSvc = FriendsService();
  final _moderationSvc = ModerationService();

  late UserModel _user = widget.user;
  FriendshipState _state = FriendshipState.none;
  bool _busy = false;

  StreamSubscription<FriendshipState>? _stateSub;

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _refreshUser();
    _listenState();
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshUser() async {
    final fresh = await _firestoreSvc.getUserProfile(widget.user.uid);
    if (!mounted || fresh == null) return;
    setState(() => _user = fresh);
  }

  void _listenState() {
    if (_myUid.isEmpty) return;
    _stateSub?.cancel();
    _stateSub = _friendsSvc
        .watchFriendshipState(myUid: _myUid, otherUid: widget.user.uid)
        .listen((s) {
      if (!mounted) return;
      setState(() => _state = s);
    });
  }

  // ---------- Friendship actions ----------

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
          '${_user.name ?? '@${_user.usernameLower ?? ''}'} больше не будет в вашем списке.',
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
            otherUserName: _user.name ?? '',
            otherUserAvatar: _user.avatarUrl ?? '',
          ),
        ),
      );
    } catch (_) {
      _toast('Не удалось открыть чат', error: true);
    }
  }

  // ---------- Moderation actions ----------

  Future<void> _blockUser() async {
    if (_myUid.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Заблокировать пользователя?'),
        content: Text(
          '${_user.name ?? 'Пользователь'} больше не сможет '
          'видеть вашу анкету и связываться с вами.',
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
      _toast('Не удалось заблокировать: $e', error: true);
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
      _toast('Не удалось отправить жалобу: $e', error: true);
    }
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

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: Column(
          children: [
            Stack(
              children: [
                _ProfileHeader(user: _user),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 4,
                  left: 4,
                  child: _RoundIcon(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 4,
                  right: 4,
                  child: _RoundIcon(
                    icon: Icons.more_horiz_rounded,
                    onTap: _showActionsSheet,
                  ),
                ),
              ],
            ),
            if (_state != FriendshipState.self)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _buildActionRow(scheme),
              ),
            const _ProfileTabBar(),
            Expanded(
              child: TabBarView(
                children: [
                  _AboutTab(user: _user),
                  _PhotoAlbumTab(user: _user),
                  _MusicTab(user: _user),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow(ColorScheme scheme) {
    return Row(
      children: [
        Expanded(child: _buildPrimaryAction(scheme)),
        const SizedBox(width: 10),
        _SecondaryAction(
          icon: Icons.chat_bubble_outline_rounded,
          onTap: _state == FriendshipState.friends ? _openChat : null,
        ),
      ],
    );
  }

  Widget _buildPrimaryAction(ColorScheme scheme) {
    if (_busy) {
      return _PrimaryButton(
        icon: Icons.hourglass_top_rounded,
        label: '…',
        colorBg: scheme.primary,
        colorFg: scheme.onPrimary,
        onPressed: null,
        isLoading: true,
      );
    }
    switch (_state) {
      case FriendshipState.self:
        return const SizedBox.shrink();
      case FriendshipState.friends:
        return _PrimaryButton(
          icon: Icons.check_rounded,
          label: 'Вы друзья',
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
}

// ============================================================
// Header
// ============================================================

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const double avatarBoxSize = 108;
    const double bannerVerticalPadding = 28;
    const double bannerHeight =
        avatarBoxSize + 2 * bannerVerticalPadding;
    const double gapBelowBanner = 14;
    final topInset = MediaQuery.of(context).padding.top;

    final hasCover =
        user.coverImageUrl != null && user.coverImageUrl!.isNotEmpty;

    return Container(
      width: double.infinity,
      color: scheme.surface,
      child: Column(
        children: [
          Container(
            height: bannerHeight + topInset,
            width: double.infinity,
            padding: EdgeInsets.only(top: topInset),
            decoration: BoxDecoration(
              image: hasCover
                  ? DecorationImage(
                      image: NetworkImage(user.coverImageUrl!),
                      fit: BoxFit.cover,
                      onError: (_, __) {},
                    )
                  : null,
              gradient: hasCover
                  ? null
                  : LinearGradient(
                      colors: [
                        scheme.primary,
                        scheme.primary.withOpacity(0.78),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
            ),
            alignment: Alignment.center,
            child: _CenterAvatar(user: user),
          ),
          const SizedBox(height: gapBelowBanner),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  user.nameAndAge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (user.hasVerificationBadge) ...[
                const SizedBox(width: 6),
                Icon(Icons.verified_rounded,
                    color: scheme.primary, size: 20),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _UsernameChip(user: user),
          if (user.city?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.location_on_rounded,
                    color: scheme.onSurface.withOpacity(0.5), size: 15),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    user.city!,
                    style: TextStyle(
                      color: scheme.onSurface.withOpacity(0.7),
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _CenterAvatar extends StatelessWidget {
  const _CenterAvatar({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar =
        user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    const double avatarSize = 96;

    return Container(
      width: avatarSize,
      height: avatarSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.surfaceContainerHighest,
        border: Border.all(color: scheme.surface, width: 4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        image: hasAvatar
            ? DecorationImage(
                image: NetworkImage(user.avatarUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: hasAvatar
          ? null
          : Icon(
              Icons.person_rounded,
              color: scheme.onSurface.withOpacity(0.4),
              size: 44,
            ),
    );
  }
}

class _UsernameChip extends StatelessWidget {
  const _UsernameChip({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final username = user.username ?? user.usernameLower ?? '';
    if (username.isEmpty) return const SizedBox.shrink();
    return Container(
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
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: Colors.black.withOpacity(0.35),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Tab bar
// ============================================================

class _ProfileTabBar extends StatelessWidget implements PreferredSizeWidget {
  const _ProfileTabBar();

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      child: TabBar(
        indicatorColor: scheme.primary,
        indicatorWeight: 2.5,
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurface.withOpacity(0.5),
        labelStyle:
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        tabs: const [
          Tab(text: 'О себе'),
          Tab(text: 'Фотоальбом'),
          Tab(text: 'Музыка'),
        ],
      ),
    );
  }
}

// ============================================================
// Tabs
// ============================================================

class _AboutTab extends StatelessWidget {
  const _AboutTab({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final about = (user.about ?? '').trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        _SectionCard(
          title: 'О себе',
          icon: Icons.info_outline_rounded,
          child: Text(
            about.isEmpty
                ? 'Этот пользователь пока ничего не рассказал.'
                : about,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: about.isEmpty
                  ? scheme.onSurface.withOpacity(0.55)
                  : scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _VerificationCard(user: user),
      ],
    );
  }
}

class _PhotoAlbumTab extends StatelessWidget {
  const _PhotoAlbumTab({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final photos = user.photoAlbum ?? const <String>[];

    if (photos.isEmpty) {
      return _EmptyTab(
        icon: Icons.photo_library_outlined,
        title: 'Альбом пуст',
        subtitle: 'Пользователь пока не добавил фотографии.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Фотоальбом',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface),
            ),
            Text(
              '${photos.length}',
              style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withOpacity(0.65)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1,
          ),
          itemCount: photos.length,
          itemBuilder: (context, i) => _PhotoTile(
            url: photos[i],
            onTap: () => _openViewer(context, photos, i),
          ),
        ),
      ],
    );
  }

  void _openViewer(BuildContext context, List<String> photos, int startIndex) {
    final controller = PageController(initialPage: startIndex);
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.9),
      builder: (_) => Stack(
        children: [
          PageView.builder(
            controller: controller,
            itemCount: photos.length,
            itemBuilder: (_, i) => Center(
              child: InteractiveViewer(
                child: Image.network(photos[i], fit: BoxFit.contain),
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

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.url, required this.onTap});
  final String url;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              Container(color: scheme.surfaceContainerHighest),
        ),
      ),
    );
  }
}

class _MusicTab extends StatelessWidget {
  const _MusicTab({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final albums = user.favoriteAlbums ?? const <FavoriteAlbum>[];

    if (albums.isEmpty) {
      return _EmptyTab(
        icon: Icons.library_music_outlined,
        title: 'Музыка не указана',
        subtitle: 'Пользователь пока не добавил любимые альбомы.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Любимая музыка',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            Text(
              '${albums.length}',
              style: TextStyle(
                fontSize: 14,
                color: scheme.onSurface.withOpacity(0.65),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemCount: albums.length,
          itemBuilder: (context, i) => _AlbumTile(album: albums[i]),
        ),
      ],
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({required this.album});
  final FavoriteAlbum album;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (album.imageUrl != null && album.imageUrl!.isNotEmpty)
            Image.network(
              album.imageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallback(),
            )
          else
            _fallback(),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.65),
                  ],
                  stops: const [0.55, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  album.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  album.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.85),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A4A55), Color(0xFF1E1E24)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.album_rounded,
          color: Colors.white54, size: 44),
    );
  }
}

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: scheme.onSurface.withOpacity(0.25)),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: scheme.onSurface.withOpacity(0.6),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Section cards
// ============================================================

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.icon,
  });
  final String title;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: scheme.onSurface.withOpacity(0.65)),
                const SizedBox(width: 6),
              ],
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final verified = user.hasVerificationBadge;
    final color = verified ? AppColors.success : scheme.onSurface.withOpacity(0.5);
    final icon = verified ? Icons.verified_rounded : Icons.shield_outlined;
    final title = verified ? 'Профиль верифицирован' : 'Не верифицирован';
    final subtitle = verified
        ? 'Личность пользователя подтверждена'
        : 'Пользователь не прошёл верификацию';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withOpacity(0.65))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Buttons
// ============================================================

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.icon,
    required this.label,
    required this.colorBg,
    required this.colorFg,
    required this.onPressed,
    this.isLoading = false,
  });
  final IconData icon;
  final String label;
  final Color colorBg;
  final Color colorFg;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: isLoading
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorFg,
              ),
            )
          : Icon(icon, size: 18, color: colorFg),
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

class _SecondaryAction extends StatelessWidget {
  const _SecondaryAction({required this.icon, required this.onTap});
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
