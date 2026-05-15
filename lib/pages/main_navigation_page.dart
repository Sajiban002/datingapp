
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/call_model.dart';
import 'package:dating_app/pages/call_page.dart';
import 'package:dating_app/pages/chat_list_page.dart';
import 'package:dating_app/pages/home_page.dart';
import 'package:dating_app/pages/map_page.dart';
import 'package:dating_app/pages/my_profile_page.dart';
import 'package:dating_app/pages/rooms/rooms_list_page.dart';
import 'package:dating_app/services/call_service.dart';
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
  final Set<String> _shownNotifIds = <String>{};
  final Set<String> _handledCallIds = <String>{};
  bool _firstBatch = true;
  bool _callPageOpen = false;

  final CallService _callService = CallService();

  static const List<Widget> _pages = <Widget>[
    HomePage(),
    MapPage(),
    RoomsListPage(),
    ChatListPage(),
    MyProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _listenNotifications();
    _listenIncomingCalls();
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _incomingCallSub?.cancel();
    _callService.dispose();
    super.dispose();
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

    Color color;
    IconData icon;
    if (kind == 'verification_approved') {
      color = AppColors.success;
      icon = Icons.verified_rounded;
    } else if (kind == 'verification_rejected') {
      color = AppColors.error;
      icon = Icons.cancel_outlined;
    } else if (kind == 'friend_request_accepted') {
      color = AppColors.brand;
      icon = Icons.people_alt_rounded;
    } else {
      color = AppColors.info;
      icon = Icons.notifications_active_rounded;
    }

    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surface,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withOpacity(0.3)),
        ),
        content: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: secondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    d.reference.update({'read': true}).catchError((_) {});
  }

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack держит все страницы живыми и просто переключает
    // видимый слой. Это убирает «мигание»/перезагрузку списков и
    // переподключение стримов при переключении вкладок.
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
        type: BottomNavigationBarType.fixed,
        backgroundColor: scheme.surface,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurface.withOpacity(0.5),
        showSelectedLabels: true,
        showUnselectedLabels: false,
        elevation: 0,
        selectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
