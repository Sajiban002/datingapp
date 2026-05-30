
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/chat_model.dart';
import 'package:dating_app/models/like_request_model.dart';
import 'package:dating_app/pages/chat_page.dart';
import 'package:dating_app/pages/friends_search_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/mute_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:timeago/timeago.dart' as timeago;

class ChatListPage extends StatefulWidget {
  const ChatListPage({Key? key}) : super(key: key);

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final FirestoreService _firestoreService = FirestoreService();
  final ModerationService _moderationService = ModerationService();
  final String? currentUserId = FirebaseAuth.instance.currentUser?.uid;

  final MuteService _muteService = MuteService();

  Set<String> _hiddenUids = const {};
  Set<String> _favChatIds = const {};
  Set<String> _mutedUids = const {};
  Set<String> _hiddenChatIds = const {};
  StreamSubscription<Set<String>>? _hiddenSub;
  StreamSubscription<Set<String>>? _favSub;
  StreamSubscription<Set<String>>? _mutedSub;
  StreamSubscription<Set<String>>? _hiddenChatsSub;

  int _retryNonce = 0;

  @override
  void initState() {
    super.initState();
    timeago.setLocaleMessages('ru', timeago.RuMessages());
    final uid = currentUserId;
    if (uid != null) {
      _hiddenSub = _moderationService.watchHiddenUids(uid).listen((set) {
        if (!mounted) return;
        setState(() => _hiddenUids = set);
      });
      _favSub = _firestoreService.watchFavoriteChatIds(uid).listen((set) {
        if (!mounted) return;
        setState(() => _favChatIds = set);
      });
      _mutedSub = _muteService.watchMutedUids(uid).listen((set) {
        if (!mounted) return;
        setState(() => _mutedUids = set);
      });
      _hiddenChatsSub =
          _firestoreService.watchHiddenChatIds(uid).listen((set) {
        if (!mounted) return;
        setState(() => _hiddenChatIds = set);
      });
    }
  }

  @override
  void dispose() {
    _hiddenSub?.cancel();
    _favSub?.cancel();
    _mutedSub?.cancel();
    _hiddenChatsSub?.cancel();
    super.dispose();
  }

  Future<void> _showChatMenu(
      String chatId, String otherUserId, String otherName) async {
    final uid = currentUserId;
    if (uid == null) return;
    final scheme = Theme.of(context).colorScheme;
    final isFav = _favChatIds.contains(chatId);
    final isMuted = _mutedUids.contains(otherUserId);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(otherName,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface)),
            ),
            ListTile(
              leading: Icon(
                  isFav ? Icons.star_rounded : Icons.star_border_rounded,
                  color: const Color(0xFFFFC042)),
              title: Text(
                  isFav ? 'Убрать из избранного' : 'В избранное'),
              onTap: () {
                Navigator.pop(ctx);
                _firestoreService.setChatFavorite(
                    myUid: uid, chatId: chatId, favorite: !isFav);
              },
            ),
            ListTile(
              leading: Icon(
                  isMuted
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_rounded,
                  color: scheme.onSurface.withOpacity(0.7)),
              title: Text(isMuted ? 'Включить звук' : 'Без звука'),
              onTap: () {
                Navigator.pop(ctx);
                if (isMuted) {
                  _muteService.unmute(myUid: uid, otherUid: otherUserId);
                } else {
                  _muteService.mute(myUid: uid, otherUid: otherUserId);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded,
                  color: Color(0xFFFF4D6D)),
              title: const Text('Удалить у себя',
                  style: TextStyle(color: Color(0xFFFF4D6D))),
              onTap: () async {
                Navigator.pop(ctx);
                await _confirmHideChat(chatId, otherName);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmHideChat(String chatId, String otherName) async {
    final uid = currentUserId;
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18)),
        title: const Text('Удалить чат у себя?'),
        content: Text(
            'Чат с $otherName исчезнет из вашего списка. У собеседника '
            'переписка останется.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF4D6D),
              foregroundColor: Colors.white,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _firestoreService.hideChatForMe(myUid: uid, chatId: chatId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось: $e')),
      );
    }
  }

  Future<bool> _confirmOpenChatWith(String otherUserId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(otherUserId)
          .get();
      final verified = doc.data()?['isVerified'] == true;
      if (verified) return true;
    } catch (_) {
    }

    if (!mounted) return false;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: Row(
          children: const [
            Icon(Icons.shield_outlined, color: AppColors.warning),
            SizedBox(width: 10),
            Expanded(child: Text('Профиль не верифицирован')),
          ],
        ),
        content: const Text(
          'Этот пользователь не прошёл проверку личности. '
          'Будьте внимательны: не делитесь личными данными и будьте осторожны. '
          'Продолжить общение?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Продолжить'),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(
          backgroundColor: scheme.surface,
          surfaceTintColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          title: Text(
            'Сообщения',
            style: GoogleFonts.inter(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: scheme.onSurface,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Найти друзей по нику',
              icon: const Icon(Icons.person_add_alt_1_rounded,
                  color: AppColors.brand),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const FriendsSearchPage(),
                  ),
                );
              },
            ),
            const SizedBox(width: 4),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(49),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  bottom: BorderSide(color: dividerColor),
                ),
              ),
              child: TabBar(
                labelColor: AppColors.brand,
                unselectedLabelColor: scheme.onSurface.withOpacity(0.5),
                indicatorColor: AppColors.brand,
                labelStyle:
                    GoogleFonts.inter(fontWeight: FontWeight.w600),
                tabs: const [
                  Tab(text: 'ЗАПРОСЫ'),
                  Tab(text: 'ЧАТЫ'),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildRequestsList(),
            _buildChatsList(),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestsList() {
    if (currentUserId == null) {
      return const Center(child: Text('Ошибка: пользователь не найден.'));
    }

    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return StreamBuilder<List<LikeRequestModel>>(
      key: ValueKey('requests-$_retryNonce'),
      stream: _firestoreService.getIncomingLikeRequestsStream(currentUserId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        if (snapshot.hasError) {
          return _buildErrorView(
            secondary: secondary,
            muted: muted,
            error: snapshot.error,
          );
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.inbox_outlined,
                  size: 80,
                  color: muted,
                ),
                const SizedBox(height: 16),
                Text(
                  'У вас пока нет новых запросов',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    color: secondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Свайпайте анкеты, чтобы найти кого-то интересного!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: muted,
                  ),
                ),
              ],
            ),
          );
        }

        final requests = snapshot.data!
            .where((r) => !_hiddenUids.contains(r.senderId))
            .toList();

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: requests.length,
          itemBuilder: (context, index) {
            final request = requests[index];
            return _buildRequestCard(request);
          },
        );
      },
    );
  }

  Widget _buildRequestCard(LikeRequestModel request) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.brand,
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: request.senderAvatarUrl.isNotEmpty
                        ? Image.network(
                            request.senderAvatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                _buildDefaultAvatar(),
                          )
                        : _buildDefaultAvatar(),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.brand,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.surface, width: 2),
                    ),
                    child: const Icon(
                      Icons.favorite,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.senderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'хочет с вами общаться!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: secondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () async {
                            try {
                              await _firestoreService.acceptLikeRequest(
                                request.id,
                                request.senderId,
                                currentUserId!,
                              );
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Теперь вы можете общаться с ${request.senderName}!',
                                    ),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Ошибка: $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brand,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          child: Text(
                            'Принять',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            _firestoreService.declineLikeRequest(request.id);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: scheme.onSurface,
                            side: BorderSide(color: dividerColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          child: Text(
                            'Отклонить',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              color: secondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatsList() {
    if (currentUserId == null) {
      return const Center(child: Text('Ошибка: пользователь не найден.'));
    }

    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return StreamBuilder<List<ChatModel>>(
      key: ValueKey('chats-$_retryNonce'),
      stream: _firestoreService.getChatsStream(currentUserId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        if (snapshot.hasError) {
          return _buildErrorView(
            secondary: secondary,
            muted: muted,
            error: snapshot.error,
          );
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.chat_bubble_outline,
                  size: 80,
                  color: muted,
                ),
                const SizedBox(height: 16),
                Text(
                  'У вас пока нет активных чатов',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    color: secondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Принимайте запросы на общение, чтобы начать чат!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: muted,
                  ),
                ),
              ],
            ),
          );
        }

        final chats = snapshot.data!.where((c) {
          final other = c.getOtherUserId(currentUserId!);
          if (_hiddenUids.contains(other)) return false;
          if (_hiddenChatIds.contains(c.id)) return false; // удалён у себя
          return true;
        }).toList();

        // Избранные чаты — наверх (порядок внутри сохраняется).
        chats.sort((a, b) {
          final fa = _favChatIds.contains(a.id) ? 0 : 1;
          final fb = _favChatIds.contains(b.id) ? 0 : 1;
          return fa.compareTo(fb);
        });

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: chats.length,
          itemBuilder: (context, index) {
            final chat = chats[index];
            return _buildChatCard(chat);
          },
        );
      },
    );
  }

  Widget _buildChatCard(ChatModel chat) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    final otherUserId = chat.getOtherUserId(currentUserId!);
    final unreadCount = chat.getUnreadCount(currentUserId!);

    final otherUserData = chat.participantsData?[otherUserId];
    final otherUserName = otherUserData?['name'] ?? 'Пользователь';
    final otherUserAvatar = otherUserData?['avatarUrl'] ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dividerColor),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            final ok = await _confirmOpenChatWith(otherUserId);
            if (!ok || !mounted) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ChatPage(
                  chatId: chat.id,
                  otherUserId: otherUserId,
                  otherUserName: otherUserName,
                  otherUserAvatar: otherUserAvatar,
                ),
              ),
            );
          },
          onLongPress: () =>
              _showChatMenu(chat.id, otherUserId, otherUserName),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Stack(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: unreadCount > 0
                              ? AppColors.brand
                              : dividerColor,
                          width: 2,
                        ),
                      ),
                      child: ClipOval(
                        child: otherUserAvatar.isNotEmpty
                            ? Image.network(
                                otherUserAvatar,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    _buildDefaultAvatar(),
                              )
                            : _buildDefaultAvatar(),
                      ),
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.brand,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: scheme.surface, width: 2),
                          ),
                          child: Text(
                            unreadCount > 9 ? '9+' : '$unreadCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        otherUserName,
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: unreadCount > 0
                              ? FontWeight.bold
                              : FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        chat.lastMessage,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: unreadCount > 0
                              ? scheme.onSurface
                              : secondary,
                          fontWeight: unreadCount > 0
                              ? FontWeight.w500
                              : FontWeight.normal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      timeago.format(
                        chat.lastMessageTimestamp.toDate(),
                        locale: 'ru',
                      ),
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorView({
    required Color secondary,
    required Color muted,
    required Object? error,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final raw = error?.toString() ?? 'Неизвестная ошибка';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_rounded, size: 56, color: muted),
            const SizedBox(height: 14),
            Text(
              'Не удалось загрузить',
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              raw,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: secondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _retryNonce++),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Попробовать ещё раз'),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDefaultAvatar() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        Icons.person,
        size: 32,
        color: scheme.onSurface.withOpacity(0.45),
      ),
    );
  }
}