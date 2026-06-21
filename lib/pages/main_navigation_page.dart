
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/call_model.dart';
import 'package:dating_app/models/chat_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:dating_app/pages/call_page.dart';
import 'package:dating_app/pages/chat_list_page.dart';
import 'package:dating_app/pages/chat_page.dart';
import 'package:dating_app/pages/home_page.dart';
import 'package:dating_app/pages/mapbox_map_page.dart';
import 'package:dating_app/pages/my_profile_page.dart';
import 'package:dating_app/pages/rooms/rooms_list_page.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/call_service.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/in_app_banner_service.dart';
import 'package:dating_app/services/mute_service.dart';
import 'package:dating_app/services/notification_settings_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  int _selectedIndex = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notifSub;
  StreamSubscription<List<CallModel>>? _incomingCallSub;
  StreamSubscription<List<ChatModel>>? _chatsSub;
  StreamSubscription<Set<String>>? _mutedSub;
  final Set<String> _shownNotifIds = <String>{};
  final Set<String> _handledCallIds = <String>{};
  final Map<String, Timestamp> _lastSeenChat = <String, Timestamp>{};
  Set<String> _mutedUids = <String>{};
  bool _firstBatch = true;
  bool _callPageOpen = false;
  bool _firstChatsBatch = true;

  final CallService _callService = CallService();
  final FirestoreService _firestoreService = FirestoreService();
  final MuteService _muteService = MuteService();
  final FriendsService _friendsService = FriendsService();

  // Отслеживание присутствия избранных друзей для всплывающего «в сети».
  StreamSubscription<Set<String>>? _favSub;
  final Map<String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>
      _favPresenceSubs = {};
  final Map<String, bool> _favOnline = {};

  
  
  final ValueNotifier<bool> _mapTabActive = ValueNotifier(false);

  late final List<Widget> _pages = <Widget>[
    const HomePage(),
    MapboxMapPage(activeNotifier: _mapTabActive),
    const RoomsListPage(),
    const ChatListPage(),
    const MyProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _listenNotifications();
    _listenIncomingCalls();
    _listenChatsForBanners();
    _listenFavoritesPresence();
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _incomingCallSub?.cancel();
    _chatsSub?.cancel();
    _mutedSub?.cancel();
    _favSub?.cancel();
    for (final s in _favPresenceSubs.values) {
      s.cancel();
    }
    _favPresenceSubs.clear();
    _callService.dispose();
    _mapTabActive.dispose();
    super.dispose();
  }

  /// Подписка на присутствие избранных друзей: когда избранный друг заходит
  /// в сеть, показываем всплывающее сообщение «… сейчас в сети».
  void _listenFavoritesPresence() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _favSub = _friendsService.watchFavoriteUids(uid).listen((favs) {
      // Отписываемся от тех, кто больше не в избранном.
      for (final id in _favPresenceSubs.keys.toList()) {
        if (!favs.contains(id)) {
          _favPresenceSubs.remove(id)?.cancel();
          _favOnline.remove(id);
        }
      }
      // Подписываемся на новых избранных.
      for (final id in favs) {
        if (_favPresenceSubs.containsKey(id)) continue;
        var first = true;
        _favPresenceSubs[id] = FirebaseFirestore.instance
            .collection('users')
            .doc(id)
            .snapshots()
            .listen((doc) {
          if (!doc.exists) return;
          final u = UserModel.fromFirestore(doc);
          final online = u.isOnlineNow;
          final prev = _favOnline[id] ?? false;
          _favOnline[id] = online;
          if (first) {
            first = false; // базовое состояние — без уведомления
            return;
          }
          if (online && !prev) {
            InAppBanner.show(BannerPayload(
              throttleKey: 'fav_online_$id',
              title: u.name ?? 'Друг',
              body: 'сейчас в сети',
              avatarUrl: u.avatarUrl,
              icon: Icons.circle,
              accentColor: const Color(0xFF2EE6A1),
              category: NotifCategory.map,
              onTap: () => InAppBanner.navigatorKey.currentState?.push(
                MaterialPageRoute(builder: (_) => UserInfoPage(user: u)),
              ),
            ));
          }
        });
      }
    });
  }

  void _listenIncomingCalls() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _incomingCallSub = _callService.watchIncoming(uid).listen(
      _onIncomingCalls,
      onError: (_) {},
    );
  }

  void _onIncomingCalls(List<CallModel> calls) {
    if (!mounted || _callPageOpen) return;
    for (final call in calls) {
      if (_handledCallIds.contains(call.id)) continue;
      _handledCallIds.add(call.id);
      _openIncomingCallPage(call);
      break;
    }
  }

  Future<void> _openIncomingCallPage(CallModel call) async {
    _callPageOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CallPage(
            callId: call.id,
            callService: _callService,
            incoming: true,
            peerName: call.callerName,
            peerAvatar: call.callerAvatar,
          ),
        ),
      );
    } finally {
      _callPageOpen = false;
    }
  }

  void _listenNotifications() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _notifSub = FirebaseFirestore.instance
        .collection('notifications')
        .where('userId', isEqualTo: uid)
        .where('read', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots()
        .listen(_onNotifSnapshot, onError: (_) {});
  }

  void _onNotifSnapshot(QuerySnapshot<Map<String, dynamic>> snap) {
    if (_firstBatch) {
      _firstBatch = false;
      if (snap.docs.isNotEmpty) {
        _showNotification(snap.docs.first);
      }
      for (final d in snap.docs) {
        _shownNotifIds.add(d.id);
      }
      return;
    }
    for (final d in snap.docs) {
      if (_shownNotifIds.add(d.id)) {
        _showNotification(d);
      }
    }
  }

  void _showNotification(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    if (!mounted) return;
    final data = d.data();
    final kind = data['kind'] as String? ?? '';
    final title = data['title'] as String? ?? 'Уведомление';
    final body = data['body'] as String? ?? '';
    final fromUid = data['fromUid'] as String?;

    Color color;
    IconData icon;
    VoidCallback? onTap;
    NotifCategory? category;

    switch (kind) {
      case 'verification_approved':
        color = AppColors.success;
        icon = Icons.verified_rounded;
        break;
      case 'verification_rejected':
        color = AppColors.error;
        icon = Icons.cancel_outlined;
        break;
      case 'friend_request_accepted':
        color = AppColors.brand;
        icon = Icons.people_alt_rounded;
        category = NotifCategory.friends;
        if (fromUid != null) onTap = () { _openUserProfile(fromUid); };
        break;
      case 'like_received':
      case 'match':
        color = AppColors.brand;
        icon = Icons.favorite_rounded;
        category = NotifCategory.likes;
        if (fromUid != null) onTap = () { _openUserProfile(fromUid); };
        break;
      default:
        color = AppColors.info;
        icon = Icons.notifications_active_rounded;
    }

    InAppBanner.show(BannerPayload(
      throttleKey: 'notif:$kind:${fromUid ?? d.id}',
      title: title,
      body: body,
      icon: icon,
      accentColor: color,
      onTap: onTap,
      category: category,
    ));

    d.reference.update({'read': true}).catchError((_) {});
  }

  void _listenChatsForBanners() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    _mutedSub = _muteService.watchMutedUids(uid).listen((s) {
      _mutedUids = s;
    });

    _chatsSub = _firestoreService.getChatsStream(uid).listen((chats) {
      if (_firstChatsBatch) {
        _firstChatsBatch = false;
        for (final c in chats) {
          _lastSeenChat[c.id] = c.lastMessageTimestamp;
        }
        return;
      }
      for (final c in chats) {
        final prev = _lastSeenChat[c.id];
        _lastSeenChat[c.id] = c.lastMessageTimestamp;
        if (prev == null) continue;
        if (c.lastMessageTimestamp.compareTo(prev) <= 0) continue;

        final otherUid = c.getOtherUserId(uid);
        if (otherUid.isEmpty) continue;
        if (_mutedUids.contains(otherUid)) continue;
        if (_isViewingChat(c.id)) continue;
        if ((c.unreadCount[uid] ?? 0) <= 0) continue;

        final pData = c.participantsData;
        String name = 'Новое сообщение';
        String avatar = '';
        if (pData != null) {
          final raw = pData[otherUid];
          if (raw is Map) {
            name = (raw['name'] as String?) ?? name;
            avatar = (raw['avatarUrl'] as String?) ?? '';
          }
        }

        InAppBanner.show(BannerPayload(
          throttleKey: 'chat:$otherUid',
          title: name,
          body: c.lastMessage,
          avatarUrl: avatar,
          icon: Icons.chat_bubble_rounded,
          accentColor: AppColors.brand,
          category: NotifCategory.personalMessages,
          onTap: () => _openChatFromBanner(
            chatId: c.id,
            otherUid: otherUid,
            name: name,
            avatar: avatar,
          ),
        ));
      }
    }, onError: (_) {});
  }

  bool _isViewingChat(String chatId) => ChatPage.visibleChatId == chatId;

  void _openChatFromBanner({
    required String chatId,
    required String otherUid,
    required String name,
    required String avatar,
  }) {
    final navState = InAppBanner.navigatorKey.currentState;
    if (navState == null) return;
    navState.push(MaterialPageRoute(
      settings: RouteSettings(name: 'chat:$chatId'),
      builder: (_) => ChatPage(
        chatId: chatId,
        otherUserId: otherUid,
        otherUserName: name,
        otherUserAvatar: avatar,
      ),
    ));
  }

  Future<void> _openUserProfile(String uid) async {
    final navState = InAppBanner.navigatorKey.currentState;
    if (navState == null) return;
    final profile = await _firestoreService.getUserProfile(uid);
    if (profile == null) return;
    await navState.push(MaterialPageRoute(
      settings: RouteSettings(name: 'profile:$uid'),
      builder: (_) => UserInfoPage(user: profile),
    ));
  }

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
    
    _mapTabActive.value = index == 1;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: _CustomBottomNavBar(
        selectedIndex: _selectedIndex,
        onItemTapped: _onItemTapped,
      ),
    );
  }
}

class _CustomBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;

  const _CustomBottomNavBar({
    required this.selectedIndex,
    required this.onItemTapped,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.flame),
            activeIcon: Icon(CupertinoIcons.flame_fill),
            label: 'Лента',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.map),
            activeIcon: Icon(CupertinoIcons.map_fill),
            label: 'Карта',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.groups_outlined),
            activeIcon: Icon(Icons.groups_rounded),
            label: 'Комнаты',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.chat_bubble_2),
            activeIcon: Icon(CupertinoIcons.chat_bubble_2_fill),
            label: 'Чаты',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.person),
            activeIcon: Icon(CupertinoIcons.person_fill),
            label: 'Профиль',
          ),
        ],
        currentIndex: selectedIndex,
        onTap: onItemTapped,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurface.withOpacity(0.5),
        showSelectedLabels: true,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
    );
  }
}
