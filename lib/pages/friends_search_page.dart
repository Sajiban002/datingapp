import 'dart:async';

import 'package:dating_app/models/friend_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/widgets/gender_icon.dart';
import 'package:dating_app/widgets/online_dot.dart';
import 'package:dating_app/pages/chat_page.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/username_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class FriendsSearchPage extends StatefulWidget {
  const FriendsSearchPage({super.key, this.initialTab = 0});

  /// 0 — Поиск, 1 — Заявки, 2 — Друзья.
  final int initialTab;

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
  int _runId = 0;

  final Map<String, FriendshipState> _stateCache = {};

  UserModel? _me;
  Future<UserModel?>? _meFuture;

  late final TabController _tab =
      TabController(length: 3, vsync: this, initialIndex: widget.initialTab);

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onTextChanged);
    _loadSuggestions();
    _primeMyProfile();
  }

  Future<void> _openProfile(UserModel u) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
    );
    if (_myUid.isEmpty || !mounted) return;
    try {
      final s = await _friendsSvc.friendshipState(
        myUid: _myUid,
        otherUid: u.uid,
      );
      if (!mounted) return;
      setState(() => _stateCache[u.uid] = s);
    } catch (_) {}
  }

  void _primeMyProfile() {
    if (_myUid.isEmpty) return;
    _meFuture = _firestoreSvc.getUserProfile(_myUid).then((u) {
      _me = u;
      return u;
    }).catchError((_) => null);
  }

  Future<void> _loadSuggestions() async {
    if (_myUid.isEmpty) return;
    final myId = ++_runId;
    if (!mounted) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final hidden = await _moderationSvc.fetchHiddenUids(_myUid);
      final all = await _firestoreSvc.getProfilesForSwipe(_myUid);
      if (!mounted || myId != _runId) return;
      final filtered =
          all.where((u) => u.uid != _myUid && !hidden.contains(u.uid)).toList();
      setState(() {
        _results = filtered;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || myId != _runId) return;
      setState(() {
        _searching = false;
        _error = 'Не удалось загрузить пользователей. Попробуйте позже.';
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.removeListener(_onTextChanged);
    _searchCtrl.dispose();
    _tab.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final raw = _searchCtrl.text;
    final q = UsernameService.normalize(raw).toLowerCase();
    if (q.isEmpty && _query.isNotEmpty) {
      _debounce?.cancel();
      setState(() => _query = '');
      _loadSuggestions();
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      if (q == _query) return; 
      setState(() => _query = q);
      _runSearch(q);
    });
  }

  Future<void> _runSearch(String q) async {
    if (q.isEmpty) {
      _loadSuggestions();
      return;
    }
    final myId = ++_runId;
    if (!mounted) return;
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
      if (!mounted || myId != _runId) return;
      final filtered = res.where((u) => u.uid != _myUid).toList();
      setState(() {
        _results = filtered;
        _searching = false;
      });
      for (final u in filtered) {
        if (_stateCache.containsKey(u.uid)) continue;
        _friendsSvc.friendshipState(myUid: _myUid, otherUid: u.uid).then((s) {
          if (!mounted) return;
          setState(() => _stateCache[u.uid] = s);
        }).catchError((_) {});
      }
    } catch (e) {
      if (!mounted || myId != _runId) return;
      setState(() {
        _searching = false;
        _error = 'Не удалось выполнить поиск. Попробуйте позже.';
      });
    }
  }

  Future<void> _sendRequest(UserModel other) async {
    final scheme = Theme.of(context).colorScheme;

    final previousState = _stateCache[other.uid];
    setState(() => _stateCache[other.uid] = FriendshipState.outgoingPending);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor: scheme.inverseSurface,
        content: Text(
          'Заявка отправлена',
          style: TextStyle(color: scheme.onInverseSurface),
        ),
      ),
    );

    try {
      final me =
          _me ?? await (_meFuture ?? _firestoreSvc.getUserProfile(_myUid));
      _me = me;
      if (me == null) throw StateError('Профиль не найден');
      await _friendsSvc.sendRequest(me: me, toUid: other.uid);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (previousState != null) {
          _stateCache[other.uid] = previousState;
        } else {
          _stateCache.remove(other.uid);
        }
      });
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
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
    await _cancelOutgoingUid(other.uid);
  }

  Future<void> _cancelOutgoingUid(String toUid) async {
    await _friendsSvc.cancelOutgoing(myUid: _myUid, toUid: toUid);
    if (!mounted) return;
    setState(() => _stateCache[toUid] = FriendshipState.none);
  }

  Future<void> _accept(UserModel other) async {
    try {
      await _friendsSvc.acceptRequest(myUid: _myUid, fromUid: other.uid);
      if (!mounted) return;
      setState(() => _stateCache[other.uid] = FriendshipState.friends);
    } catch (_) {}
  }

  Future<void> _acceptIncoming(FriendRequest request) async {
    try {
      await _friendsSvc.acceptRequest(myUid: _myUid, fromUid: request.fromUid);
      if (!mounted) return;
      setState(() => _stateCache[request.fromUid] = FriendshipState.friends);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Теперь вы друзья, чат уже доступен')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось принять заявку: $e')),
      );
    }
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
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _searchCtrl,
            builder: (_, value, __) => TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Введите ник, например abc123_',
                prefixIcon: Icon(Icons.alternate_email_rounded,
                    color: scheme.onSurface.withOpacity(0.5)),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _searchCtrl.clear,
                      ),
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
            ),
          ),
        ),
        Expanded(child: _buildSearchBody(scheme)),
      ],
    );
  }

  Widget _buildSearchBody(ColorScheme scheme) {
    if (_searching) {
      return Center(
        child: CircularProgressIndicator(color: scheme.primary),
      );
    }
    if (_query.isEmpty && _results.isEmpty) {
      return _emptyState(
        scheme,
        icon: Icons.search_rounded,
        title: 'Найти по нику',
        subtitle:
            'У каждого пользователя есть уникальный @ник — введите его, чтобы найти друга и отправить заявку.',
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
          onOpenProfile: () => _openProfile(u),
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
        return StreamBuilder<List<FriendRequest>>(
          stream: _friendsSvc.watchOutgoing(_myUid),
          builder: (context, outgoingSnap) {
            final waiting = snap.connectionState == ConnectionState.waiting &&
                outgoingSnap.connectionState == ConnectionState.waiting;
            if (waiting) {
              return Center(
                child: CircularProgressIndicator(color: scheme.primary),
              );
            }
            if (snap.hasError || outgoingSnap.hasError) {
              return _emptyState(
                scheme,
                icon: Icons.error_outline_rounded,
                title: 'Не удалось загрузить заявки',
                subtitle: 'Проверьте соединение и попробуйте ещё раз.',
              );
            }

            final incoming = snap.data ?? const <FriendRequest>[];
            final outgoing = outgoingSnap.data ?? const <FriendRequest>[];
            if (incoming.isEmpty && outgoing.isEmpty) {
              return _emptyState(
                scheme,
                icon: Icons.inbox_outlined,
                title: 'Заявок пока нет',
                subtitle:
                    'Входящие и отправленные заявки будут появляться здесь сразу после действия.',
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                if (incoming.isNotEmpty) ...[
                  _RequestsSectionTitle(
                    title: 'Входящие',
                    count: incoming.length,
                  ),
                  const SizedBox(height: 8),
                  for (final r in incoming) ...[
                    _IncomingRequestTile(
                      request: r,
                      onAccept: () => _acceptIncoming(r),
                      onDecline: () => _friendsSvc.declineRequest(
                        myUid: _myUid,
                        fromUid: r.fromUid,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
                if (outgoing.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _RequestsSectionTitle(
                    title: 'Отправленные',
                    count: outgoing.length,
                  ),
                  const SizedBox(height: 8),
                  _OutgoingRequestsList(
                    requests: outgoing,
                    fetchUsers: _friendsSvc.fetchFriends,
                    onOpenProfile: _openProfile,
                    onCancel: _cancelOutgoingUid,
                  ),
                ],
              ],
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
          return Center(
              child: CircularProgressIndicator(color: scheme.primary));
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
            return StreamBuilder<Set<String>>(
              stream: _friendsSvc.watchFavoriteUids(_myUid),
              builder: (context, favSnap) {
                final favs = favSnap.data ?? const <String>{};
                final favorites =
                    users.where((u) => favs.contains(u.uid)).toList();
                final others =
                    users.where((u) => !favs.contains(u.uid)).toList();

                Widget tile(UserModel u, bool isFav) => _FriendTile(
                      user: u,
                      isFavorite: isFav,
                      onToggleFavorite: () => _friendsSvc.setFavorite(
                        myUid: _myUid,
                        friendUid: u.uid,
                        favorite: !isFav,
                      ),
                      onOpenProfile: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => UserInfoPage(user: u)),
                      ),
                      onMessage: () => _openChatWith(u),
                      onRemove: () => _confirmRemoveFriend(u),
                    );

                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    if (favorites.isNotEmpty) ...[
                      const _FriendsSectionTitle(
                        icon: Icons.star_rounded,
                        title: 'Избранные',
                      ),
                      const SizedBox(height: 8),
                      for (final u in favorites) ...[
                        tile(u, true),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 6),
                    ],
                    if (others.isNotEmpty) ...[
                      if (favorites.isNotEmpty) ...[
                        const _FriendsSectionTitle(
                          icon: Icons.group_rounded,
                          title: 'Все друзья',
                        ),
                        const SizedBox(height: 8),
                      ],
                      for (final u in others) ...[
                        tile(u, false),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
              _SafeAvatar(
                url: hasAvatar ? user.avatarUrl : null,
                radius: 24,
                bg: scheme.primary.withOpacity(0.12),
                fg: scheme.primary,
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
                        const SizedBox(width: 4),
                        GenderIcon(gender: user.gender, size: 15),
                        if (user.hasVerificationBadge) ...[
                          const SizedBox(width: 3),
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
              _ActionButton(
                  state: state,
                  onAdd: onAdd,
                  onCancel: onCancel,
                  onAccept: onAccept),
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
        return Tooltip(
          message: 'Отменить заявку',
          waitDuration: const Duration(milliseconds: 400),
          child: Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: scheme.outline),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onCancel,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.close_rounded,
                  color: scheme.onSurface.withOpacity(0.7),
                  size: 20,
                ),
              ),
            ),
          ),
        );
      case FriendshipState.incomingPending:
        return ElevatedButton(
          onPressed: onAccept,
          style: ElevatedButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            elevation: 0,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Принять',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        );
      case FriendshipState.none:
        return Tooltip(
          message: 'Добавить в друзья',
          waitDuration: const Duration(milliseconds: 400),
          child: Material(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAdd,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.person_add_alt_1_rounded,
                  color: scheme.onPrimary,
                  size: 20,
                ),
              ),
            ),
          ),
        );
    }
  }
}

class _FriendsSectionTitle extends StatelessWidget {
  const _FriendsSectionTitle({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface.withOpacity(0.72),
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendTile extends StatelessWidget {
  final UserModel user;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenProfile;
  final VoidCallback onMessage;
  final VoidCallback onRemove;

  const _FriendTile({
    required this.user,
    required this.isFavorite,
    required this.onToggleFavorite,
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
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _SafeAvatar(
                    url: hasAvatar ? user.avatarUrl : null,
                    radius: 24,
                    bg: scheme.primary.withOpacity(0.12),
                    fg: scheme.primary,
                  ),
                  if (user.isOnlineNow)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: OnlineDot(
                          size: 13, borderColor: scheme.surfaceContainerHighest),
                    ),
                ],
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
                        const SizedBox(width: 4),
                        GenderIcon(gender: user.gender, size: 15),
                        if (user.hasVerificationBadge) ...[
                          const SizedBox(width: 3),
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
                tooltip: isFavorite
                    ? 'Убрать из избранного'
                    : 'В избранное',
                onPressed: onToggleFavorite,
                icon: Icon(
                  isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: isFavorite
                      ? const Color(0xFFFFC042)
                      : scheme.onSurface.withOpacity(0.45),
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
          _SafeAvatar(
            url: hasAvatar ? request.fromAvatarUrl : null,
            radius: 24,
            bg: scheme.primary.withOpacity(0.12),
            fg: scheme.primary,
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              elevation: 0,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

class _RequestsSectionTitle extends StatelessWidget {
  const _RequestsSectionTitle({
    required this.title,
    required this.count,
  });

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface.withOpacity(0.72),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutgoingRequestsList extends StatelessWidget {
  const _OutgoingRequestsList({
    required this.requests,
    required this.fetchUsers,
    required this.onOpenProfile,
    required this.onCancel,
  });

  final List<FriendRequest> requests;
  final Future<List<UserModel>> Function(List<String> uids) fetchUsers;
  final void Function(UserModel user) onOpenProfile;
  final Future<void> Function(String uid) onCancel;

  @override
  Widget build(BuildContext context) {
    final uids = requests.map((r) => r.toUid).where((uid) => uid.isNotEmpty);
    return FutureBuilder<List<UserModel>>(
      future: fetchUsers(uids.toList()),
      builder: (context, snap) {
        final users = {
          for (final u in snap.data ?? const <UserModel>[]) u.uid: u,
        };
        return Column(
          children: [
            for (final request in requests) ...[
              _OutgoingRequestTile(
                request: request,
                user: users[request.toUid],
                loadingUser: snap.connectionState == ConnectionState.waiting,
                onOpenProfile: () {
                  final user = users[request.toUid];
                  if (user != null) onOpenProfile(user);
                },
                onCancel: () => onCancel(request.toUid),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _OutgoingRequestTile extends StatelessWidget {
  const _OutgoingRequestTile({
    required this.request,
    required this.user,
    required this.loadingUser,
    required this.onOpenProfile,
    required this.onCancel,
  });

  final FriendRequest request;
  final UserModel? user;
  final bool loadingUser;
  final VoidCallback onOpenProfile;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final username = user?.username ?? user?.usernameLower ?? '';
    final title = loadingUser
        ? 'Загрузка...'
        : user?.name?.isNotEmpty == true
            ? user!.name!
            : username.isNotEmpty
                ? '@$username'
                : 'Пользователь';

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: user == null ? null : onOpenProfile,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              _SafeAvatar(
                url: user?.avatarUrl,
                radius: 24,
                bg: scheme.primary.withOpacity(0.12),
                fg: scheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      username.isNotEmpty
                          ? '@$username'
                          : 'ID ${request.toUid.length > 8 ? request.toUid.substring(0, 8) : request.toUid}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurface.withOpacity(0.55),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: scheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Ждём',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Отменить заявку',
                onPressed: onCancel,
                icon: Icon(
                  Icons.close_rounded,
                  color: scheme.onSurface.withOpacity(0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SafeAvatar extends StatelessWidget {
  const _SafeAvatar({
    required this.url,
    required this.radius,
    required this.bg,
    required this.fg,
  });
  final String? url;
  final double radius;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(Icons.person_rounded, color: fg, size: radius * 0.9),
    );
    if (url == null || url!.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          url!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (ctx, child, p) => p == null ? child : fallback,
        ),
      ),
    );
  }
}
