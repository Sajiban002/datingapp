
import 'dart:async';

import 'package:dating_app/models/friend_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/chat_page.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/username_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class FriendsSearchPage extends StatefulWidget {
  const FriendsSearchPage({super.key});

  @override
  State<FriendsSearchPage> createState() => _FriendsSearchPageState();
}

class _FriendsSearchPageState extends State<FriendsSearchPage>
    with SingleTickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  final _usernameSvc = UsernameService();
  final _friendsSvc = FriendsService();
  final _firestoreSvc = FirestoreService();
  final _moderationSvc = ModerationService();

  Timer? _debounce;
  String _query = '';
  bool _searching = false;
  List<UserModel> _results = const [];
  String? _error;

  final Map<String, FriendshipState> _stateCache = {};

  late final TabController _tab = TabController(length: 3, vsync: this);

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _tab.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final raw = _searchCtrl.text;
    final q = UsernameService.normalize(raw).toLowerCase();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      setState(() => _query = q);
      _runSearch(q);
    });
  }

  Future<void> _runSearch(String q) async {
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final hidden = _myUid.isEmpty
          ? <String>{}
          : await _moderationSvc.fetchHiddenUids(_myUid);
      final res = await _usernameSvc.searchByUsername(
        q,
        limit: 25,
        excludeUids: hidden,
      );
      if (!mounted) return;
      final filtered = res.where((u) => u.uid != _myUid).toList();
      setState(() {
        _results = filtered;
        _searching = false;
      });
      for (final u in filtered) {
        if (_stateCache.containsKey(u.uid)) continue;
        _friendsSvc
            .friendshipState(myUid: _myUid, otherUid: u.uid)
            .then((s) {
          if (!mounted) return;
          setState(() => _stateCache[u.uid] = s);
        }).catchError((_) {});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _sendRequest(UserModel other) async {
    final scheme = Theme.of(context).colorScheme;
    try {
      final me = await _firestoreSvc.getUserProfile(_myUid);
      if (me == null) throw StateError('Профиль не найден');
      await _friendsSvc.sendRequest(me: me, toUid: other.uid);
      if (!mounted) return;
      setState(
          () => _stateCache[other.uid] = FriendshipState.outgoingPending);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: scheme.inverseSurface,
          content: Text(
            'Заявка отправлена',
            style: TextStyle(color: scheme.onInverseSurface),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: scheme.errorContainer,
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
            style: TextStyle(color: scheme.onErrorContainer),
          ),
        ),
      );
    }
  }

  Future<void> _cancelOutgoing(UserModel other) async {
    await _friendsSvc.cancelOutgoing(myUid: _myUid, toUid: other.uid);
    if (!mounted) return;
    setState(() => _stateCache[other.uid] = FriendshipState.none);
  }

  Future<void> _accept(UserModel other) async {
    try {
      await _friendsSvc.acceptRequest(myUid: _myUid, fromUid: other.uid);
      if (!mounted) return;
      setState(() => _stateCache[other.uid] = FriendshipState.friends);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: scheme.surface,
        elevation: 0,
        title: Text(
          'Найти друзей',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        bottom: TabBar(
          controller: _tab,
          labelColor: scheme.primary,
          unselectedLabelColor: scheme.onSurface.withOpacity(0.55),
          indicatorColor: scheme.primary,
          tabs: const [
            Tab(text: 'Поиск'),
            Tab(text: 'Заявки'),
            Tab(text: 'Друзья'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildSearchTab(scheme),
          _buildIncomingTab(scheme),
          _buildFriendsTab(scheme),
        ],
      ),
    );
  }

  Widget _buildSearchTab(ColorScheme scheme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Введите ник, например abc123_',
              prefixIcon: Icon(Icons.alternate_email_rounded,
                  color: scheme.onSurface.withOpacity(0.5)),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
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
        ),
        Expanded(child: _buildSearchBody(scheme)),
      ],
    );
  }

  Widget _buildSearchBody(ColorScheme scheme) {
    if (_query.isEmpty) {
      return _emptyState(
        scheme,
        icon: Icons.search_rounded,
        title: 'Найти по нику',
        subtitle:
            'У каждого пользователя есть уникальный @ник — введите его, чтобы найти друга и отправить заявку.',
      );
    }
    if (_searching) {
      return Center(
        child: CircularProgressIndicator(color: scheme.primary),
      );
    }
    if (_error != null) {
      return _emptyState(
        scheme,
        icon: Icons.error_outline_rounded,
        title: 'Ошибка',
        subtitle: _error!,
      );
    }
    if (_results.isEmpty) {
      return _emptyState(
        scheme,
        icon: Icons.person_search_rounded,
        title: 'Никого не найдено',
        subtitle: 'Проверьте правильность ника. Поиск регистронезависимый.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final u = _results[i];
        return _UserResultTile(
          user: u,
          state: _stateCache[u.uid] ?? FriendshipState.none,
          highlightPrefix: _query,
          onOpenProfile: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
          ),
          onAdd: () => _sendRequest(u),
          onCancel: () => _cancelOutgoing(u),
          onAccept: () => _accept(u),
        );
      },
    );
  }

  Widget _buildIncomingTab(ColorScheme scheme) {
    if (_myUid.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<FriendRequest>>(
      stream: _friendsSvc.watchIncoming(_myUid),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(color: scheme.primary),
          );
        }
        final reqs = snap.data ?? const [];
        if (reqs.isEmpty) {
          return _emptyState(
            scheme,
            icon: Icons.inbox_outlined,
            title: 'Нет входящих',
            subtitle: 'Здесь появятся заявки в друзья от других пользователей.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          itemCount: reqs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final r = reqs[i];
            return _IncomingRequestTile(
              request: r,
              onAccept: () =>
                  _friendsSvc.acceptRequest(myUid: _myUid, fromUid: r.fromUid),
              onDecline: () =>
                  _friendsSvc.declineRequest(myUid: _myUid, fromUid: r.fromUid),
            );
          },
        );
      },
    );
  }

  Widget _buildFriendsTab(ColorScheme scheme) {
    if (_myUid.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<String>>(
      stream: _friendsSvc.watchFriendUids(_myUid),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Center(child: CircularProgressIndicator(color: scheme.primary));
        }
        final uids = snap.data ?? const [];
        if (uids.isEmpty) {
          return _emptyState(
            scheme,
            icon: Icons.group_outlined,
            title: 'Нет друзей',
            subtitle:
                'Найдите пользователей по нику и отправьте им заявку — здесь появится список друзей.',
          );
        }
        return FutureBuilder<List<UserModel>>(
          future: _friendsSvc.fetchFriends(uids),
          builder: (context, prof) {
            if (!prof.hasData) {
              return Center(
                child: CircularProgressIndicator(color: scheme.primary),
              );
            }
            final users = prof.data!;
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              itemCount: users.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final u = users[i];
                return _FriendTile(
                  user: u,
                  onOpenProfile: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
                  ),
                  onMessage: () => _openChatWith(u),
                  onRemove: () => _confirmRemoveFriend(u),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _openChatWith(UserModel other) async {
    try {
      final chatId = await _firestoreSvc.getOrCreateOneOnOneChat(
        myUid: _myUid,
        otherUid: other.uid,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatId: chatId,
            otherUserId: other.uid,
            otherUserName: other.name ?? '',
            otherUserAvatar: other.avatarUrl ?? '',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось открыть чат: $e')),
      );
    }
  }

  Future<void> _confirmRemoveFriend(UserModel other) async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Удалить из друзей?'),
        content: Text(
          '${other.name ?? '@${other.usernameLower ?? ''}'} больше не будет в вашем списке. Вы сможете снова отправить заявку позже.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _friendsSvc.removeFriend(myUid: _myUid, otherUid: other.uid);
    if (!mounted) return;
    setState(() => _stateCache[other.uid] = FriendshipState.none);
  }

  Widget _emptyState(
    ColorScheme scheme, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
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
    );
  }
}

class _UserResultTile extends StatelessWidget {
  final UserModel user;
  final FriendshipState state;
  final String highlightPrefix;
  final VoidCallback onOpenProfile;
  final VoidCallback onAdd;
  final VoidCallback onCancel;
  final VoidCallback onAccept;

  const _UserResultTile({
    required this.user,
    required this.state,
    required this.highlightPrefix,
    required this.onOpenProfile,
    required this.onAdd,
    required this.onCancel,
    required this.onAccept,
  });

  static TextSpan _buildHighlightedUsername({
    required String username,
    required String usernameLower,
    required String prefix,
    required Color baseColor,
    required Color matchColor,
  }) {
    final base = TextStyle(
      fontSize: 12.5,
      color: baseColor,
    );
    final match = TextStyle(
      fontSize: 12.5,
      color: matchColor,
      fontWeight: FontWeight.w700,
    );
    if (prefix.isEmpty || !usernameLower.startsWith(prefix)) {
      return TextSpan(text: '@$username', style: base);
    }
    final cut = prefix.length;
    return TextSpan(
      style: base,
      children: [
        TextSpan(text: '@', style: base),
        TextSpan(text: username.substring(0, cut), style: match),
        TextSpan(text: username.substring(cut), style: base),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    final username = user.username ?? user.usernameLower ?? '';

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenProfile,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primary.withOpacity(0.12),
                backgroundImage:
                    hasAvatar ? NetworkImage(user.avatarUrl!) : null,
                child: hasAvatar
                    ? null
                    : Icon(Icons.person_rounded,
                        color: scheme.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name?.isNotEmpty == true
                                ? user.name!
                                : '@$username',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (user.hasVerificationBadge) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.verified_rounded,
                              size: 16, color: scheme.primary),
                        ],
                      ],
                    ),
                    if (username.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: _buildHighlightedUsername(
                            username: username,
                            usernameLower:
                                user.usernameLower ?? username.toLowerCase(),
                            prefix: highlightPrefix,
                            baseColor: scheme.onSurface.withOpacity(0.55),
                            matchColor: scheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _ActionButton(state: state,
                  onAdd: onAdd, onCancel: onCancel, onAccept: onAccept),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final FriendshipState state;
  final VoidCallback onAdd;
  final VoidCallback onCancel;
  final VoidCallback onAccept;

  const _ActionButton({
    required this.state,
    required this.onAdd,
    required this.onCancel,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (state) {
      case FriendshipState.self:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            'Это вы',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withOpacity(0.5),
            ),
          ),
        );
      case FriendshipState.friends:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: scheme.primary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_rounded, size: 15, color: scheme.primary),
              const SizedBox(width: 4),
              Text('Друзья',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  )),
            ],
          ),
        );
      case FriendshipState.outgoingPending:
        return OutlinedButton(
          onPressed: onCancel,
          style: OutlinedButton.styleFrom(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            side: BorderSide(color: scheme.outline),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            'Отменить',
            style: TextStyle(
              fontSize: 12.5,
              color: scheme.onSurface,
            ),
          ),
        );
      case FriendshipState.incomingPending:
        return ElevatedButton(
          onPressed: onAccept,
          style: ElevatedButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Принять',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        );
      case FriendshipState.none:
        return ElevatedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
          label: const Text('Добавить'),
          style: ElevatedButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            elevation: 0,
            textStyle: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
    }
  }
}

class _FriendTile extends StatelessWidget {
  final UserModel user;
  final VoidCallback onOpenProfile;
  final VoidCallback onMessage;
  final VoidCallback onRemove;

  const _FriendTile({
    required this.user,
    required this.onOpenProfile,
    required this.onMessage,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar = user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    final username = user.username ?? user.usernameLower ?? '';

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenProfile,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primary.withOpacity(0.12),
                backgroundImage:
                    hasAvatar ? NetworkImage(user.avatarUrl!) : null,
                child: hasAvatar
                    ? null
                    : Icon(Icons.person_rounded,
                        color: scheme.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name?.isNotEmpty == true
                                ? user.name!
                                : '@$username',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (user.hasVerificationBadge) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.verified_rounded,
                              size: 16, color: scheme.primary),
                        ],
                      ],
                    ),
                    if (username.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '@$username',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Открыть чат',
                onPressed: onMessage,
                icon: Icon(Icons.chat_bubble_outline_rounded,
                    color: scheme.primary),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded,
                    color: scheme.onSurface.withOpacity(0.55)),
                onSelected: (v) {
                  if (v == 'remove') onRemove();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(Icons.person_remove_alt_1_rounded,
                            size: 18, color: scheme.error),
                        const SizedBox(width: 8),
                        Text('Удалить из друзей',
                            style: TextStyle(color: scheme.error)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomingRequestTile extends StatelessWidget {
  final FriendRequest request;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  const _IncomingRequestTile({
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar =
        request.fromAvatarUrl != null && request.fromAvatarUrl!.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: scheme.primary.withOpacity(0.12),
            backgroundImage:
                hasAvatar ? NetworkImage(request.fromAvatarUrl!) : null,
            child: hasAvatar
                ? null
                : Icon(Icons.person_rounded,
                    color: scheme.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.fromName?.isNotEmpty == true
                      ? request.fromName!
                      : '@${request.fromUsername ?? ""}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (request.fromUsername != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '@${request.fromUsername}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onDecline,
            icon: Icon(Icons.close_rounded,
                color: scheme.onSurface.withOpacity(0.55)),
            tooltip: 'Отклонить',
          ),
          ElevatedButton(
            onPressed: onAccept,
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Принять',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
