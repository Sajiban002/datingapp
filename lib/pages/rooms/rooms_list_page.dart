
import 'dart:ui';

import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/rooms/create_room_page.dart';
import 'package:dating_app/pages/subscription/paywall_page.dart';
import 'package:dating_app/pages/rooms/room_chat_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/room_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Фильтр по типу комнаты в списке.
enum _RoomPrivacyFilter { all, open, private }

class RoomsListPage extends StatefulWidget {
  const RoomsListPage({super.key});

  @override
  State<RoomsListPage> createState() => _RoomsListPageState();
}

class _RoomsListPageState extends State<RoomsListPage> {
  final _rooms = RoomService();
  final _firestore = FirestoreService();
  final _searchCtrl = TextEditingController();

  String _searchQuery = '';
  bool _verifiedOnly = false;
  _RoomPrivacyFilter _privacy = _RoomPrivacyFilter.all;
  UserModel? _me;

  @override
  void initState() {
    super.initState();
    _loadMe();
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q != _searchQuery) setState(() => _searchQuery = q);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final me = await _firestore.getUserProfile(uid);
    if (!mounted) return;
    setState(() => _me = me);
  }

  Future<void> _openCreate() async {
    if (_me == null) return;
    // Создавать комнаты могут только Pro-подписчики.
    if (!_me!.entitlements.canCreateRooms) {
      final upgraded = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const PaywallPage(highlight: SubscriptionTier.pro),
        ),
      );
      if (upgraded == true) {
        await _loadMe();
      }
      if (!mounted || !(_me?.entitlements.canCreateRooms ?? false)) return;
    }
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateRoomPage(me: _me!)),
    );
  }

  Future<void> _openRoom(RoomModel room) async {
    if (_me == null) return;

    
    if (room.isClosed && !room.participants.contains(_me!.uid)) {
      _showInfo('Эта комната закрыта. Новых участников не принимают.');
      return;
    }

    if (room.verifiedOnly && !_me!.hasVerificationBadge) {
      _showInfo('В эту комнату могут войти только верифицированные.');
      return;
    }
    if (room.genderFilter == RoomGenderFilter.female &&
        _me!.gender != Gender.female) {
      _showInfo('Эта комната только для девушек.');
      return;
    }
    if (room.genderFilter == RoomGenderFilter.male &&
        _me!.gender != Gender.male) {
      _showInfo('Эта комната только для парней.');
      return;
    }

    if (!room.participants.contains(_me!.uid)) {
      if (room.isFull) {
        _showInfo('Комната уже заполнена.');
        return;
      }
      // Приватная комната — спрашиваем пароль перед входом.
      String? password;
      if (room.isPrivate) {
        password = await _askRoomPassword(room);
        if (password == null) return; // отмена
      }
      try {
        final result = await _rooms.join(room,
            userId: _me!.uid, userName: _me!.name ?? '', password: password);
        if (result == JoinResult.wrongPassword) {
          _showInfo('Неверный пароль от комнаты.');
          return;
        }
        if (result == JoinResult.pending) {
          _showInfo(
              'Заявка отправлена. Дождитесь одобрения создателя комнаты.');
          return;
        }
      } catch (e) {
        _showInfo('Не удалось войти: $e');
        return;
      }
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RoomChatPage(roomId: room.id, me: _me!),
      ),
    );
  }

  void _showInfo(String msg) {
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: TextStyle(color: scheme.surface)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.onSurface,
    ));
  }

  /// Диалог ввода пароля приватной комнаты. Возвращает введённый пароль
  /// или null, если пользователь отменил.
  Future<String?> _askRoomPassword(RoomModel room) async {
    final ctrl = TextEditingController();
    final scheme = Theme.of(context).colorScheme;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.lock_rounded, size: 20),
            SizedBox(width: 8),
            Expanded(child: Text('Приватная комната')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Чтобы войти в «${room.title}», введите пароль.',
              style: TextStyle(
                  fontSize: 13, color: scheme.onSurface.withOpacity(0.7)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Пароль',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Войти'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _leaveRoom(RoomModel room) async {
    if (_me == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Покинуть комнату?'),
        content: Text(
          'Вы выйдете из «${room.title}». '
          'Вернуться можно будет, только если комната останется открытой.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Покинуть'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _rooms.leave(room.id,
          userId: _me!.uid, userName: _me!.name ?? '');
      if (!mounted) return;
      _showInfo('Вы покинули «${room.title}»');
    } catch (e) {
      if (!mounted) return;
      _showInfo('Не удалось выйти: $e');
    }
  }

  void _showRoomPreview(RoomModel room, Rect originRect) {
    if (_me == null) return;
    HapticFeedback.mediumImpact();
    final isParticipant = room.participants.contains(_me!.uid);
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'room-preview',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, _, __) {
        final t = Curves.easeOutCubic.transform(anim.value);
        return _RoomPreviewOverlay(
          room: room,
          isParticipant: isParticipant,
          originRect: originRect,
          t: t,
          onOpen: () {
            Navigator.pop(ctx);
            _openRoom(room);
          },
          onLeave: () {
            Navigator.pop(ctx);
            _leaveRoom(room);
          },
          onClose: () => Navigator.pop(ctx),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Комнаты'),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: dividerColor),
        ),
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildPrivacyFilter(),
          Expanded(child: _buildList()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Создать'),
      ),
    );
  }

  Widget _buildSearchBar() {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: dividerColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _searchCtrl,
                style: TextStyle(fontSize: 14, color: scheme.onSurface),
                cursorColor: AppColors.brand,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Поиск по названию...',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurface.withOpacity(0.45),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: scheme.onSurface.withOpacity(0.45),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: scheme.onSurface.withOpacity(0.55),
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _VerifiedToggle(
            value: _verifiedOnly,
            onChanged: (v) => setState(() => _verifiedOnly = v),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyFilter() {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;

    Widget chip(String label, _RoomPrivacyFilter v, IconData icon) {
      final active = _privacy == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: () => setState(() => _privacy = v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: active
                  ? scheme.primary.withOpacity(0.12)
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
              border:
                  Border.all(color: active ? scheme.primary : dividerColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 14,
                    color: active
                        ? scheme.primary
                        : scheme.onSurface.withOpacity(0.6)),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active
                        ? scheme.primary
                        : scheme.onSurface.withOpacity(0.75),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      color: scheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
      child: Row(
        children: [
          chip('Все', _RoomPrivacyFilter.all, Icons.apps_rounded),
          chip('Открытые', _RoomPrivacyFilter.open, Icons.public_rounded),
          chip('Приватные', _RoomPrivacyFilter.private, Icons.lock_rounded),
        ],
      ),
    );
  }

  Widget _buildList() {
    final myUid = _me?.uid;
    return StreamBuilder<List<RoomModel>>(
      stream: _rooms.watchRooms(
        verifiedOnlyFilter: _verifiedOnly,
      ),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        var rooms = snap.data ?? [];

        
        rooms = rooms.where((r) {
          if (!r.isClosed) return true;
          return myUid != null && r.participants.contains(myUid);
        }).toList();

        
        if (_searchQuery.isNotEmpty) {
          rooms = rooms
              .where((r) =>
                  r.title.toLowerCase().contains(_searchQuery) ||
                  r.createdByName.toLowerCase().contains(_searchQuery))
              .toList();
        }

        // Фильтр по типу комнаты: открытые / приватные.
        if (_privacy == _RoomPrivacyFilter.open) {
          rooms = rooms.where((r) => !r.isPrivate).toList();
        } else if (_privacy == _RoomPrivacyFilter.private) {
          rooms = rooms.where((r) => r.isPrivate).toList();
        }

        if (rooms.isEmpty) {
          return _EmptyState(isSearch: _searchQuery.isNotEmpty);
        }

        // Полные комнаты (где меня нет) уходят вниз под заголовок «ПОЛНЫЕ».
        bool isFullForMe(RoomModel r) =>
            r.isFull && !(myUid != null && r.participants.contains(myUid));
        final available = rooms.where((r) => !isFullForMe(r)).toList();
        final full = rooms.where(isFullForMe).toList();

        Widget tile(RoomModel r) => _RoomTile(
              room: r,
              myUid: myUid,
              onTap: () => _openRoom(r),
              onLongPress: (rect) => _showRoomPreview(r, rect),
            );

        return NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (n) {
            n.disallowIndicator();
            return false;
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
            children: [
              for (final r in available) ...[
                tile(r),
                const SizedBox(height: 10),
              ],
              if (full.isNotEmpty) ...[
                const _RoomsSectionHeader(label: 'ПОЛНЫЕ'),
                const SizedBox(height: 10),
                for (final r in full) ...[
                  Opacity(opacity: 0.6, child: tile(r)),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _VerifiedToggle extends StatelessWidget {
  const _VerifiedToggle({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: value
              ? AppColors.success.withOpacity(0.12)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          value ? Icons.verified_rounded : Icons.verified_outlined,
          size: 20,
          color: value ? AppColors.success : scheme.onSurface.withOpacity(0.5),
        ),
      ),
    );
  }
}

class _RoomTile extends StatefulWidget {
  const _RoomTile({
    required this.room,
    required this.myUid,
    required this.onTap,
    this.onLongPress,
  });
  final RoomModel room;
  final String? myUid;
  final VoidCallback onTap;
  final void Function(Rect rect)? onLongPress;

  @override
  State<_RoomTile> createState() => _RoomTileState();
}

class _RoomTileState extends State<_RoomTile> {
  final _key = GlobalKey();
  bool _pressed = false;

  void _handleLongPress() {
    final cb = widget.onLongPress;
    if (cb == null) return;
    final ctx = _key.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    cb(offset & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final myUid = widget.myUid;
    final cat = roomCategoryById(room.category);
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final altSurface = scheme.surfaceContainerHighest;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    final isParticipant = myUid != null && room.participants.contains(myUid);

    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        key: _key,
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onTap,
          onLongPress:
              widget.onLongPress == null ? null : _handleLongPress,
          onHighlightChanged: (h) {
            if (mounted) setState(() => _pressed = h);
          },
          child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: room.isClosed
                  ? scheme.onSurface.withOpacity(0.15)
                  : dividerColor,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: altSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(cat.emoji,
                    style: const TextStyle(fontSize: 22)),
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
                            room.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (room.isClosed) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.onSurface.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.lock_rounded,
                                    size: 11,
                                    color: scheme.onSurface.withOpacity(0.5)),
                                const SizedBox(width: 3),
                                Text(
                                  'Закрыта',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurface.withOpacity(0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (room.isPrivate) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: scheme.primary.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.lock_rounded,
                                    size: 11, color: scheme.primary),
                                const SizedBox(width: 3),
                                Text(
                                  'Приватная',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (room.verifiedOnly) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified_rounded,
                              size: 14, color: AppColors.success),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _buildMeta(room),
                      style: TextStyle(fontSize: 12, color: secondary),
                    ),
                    if (room.lastMessage.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        room.lastMessage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: room.isFull
                          ? AppColors.error.withOpacity(0.1)
                          : altSurface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${room.occupancy}/${room.maxParticipants}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: room.isFull ? AppColors.error : secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isParticipant)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    )
                  else
                    Icon(Icons.chevron_right_rounded,
                        size: 18, color: muted),
                ],
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  String _buildMeta(RoomModel room) {
    final parts = <String>[roomCategoryById(room.category).label];
    if (room.genderFilter != RoomGenderFilter.any) {
      parts.add(genderFilterLabel(room.genderFilter));
    }
    return parts.join(' · ');
  }
}

class _RoomsSectionHeader extends StatelessWidget {
  const _RoomsSectionHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withOpacity(0.45);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: muted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: muted.withOpacity(0.4), height: 1)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.isSearch = false});
  final bool isSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSearch ? Icons.search_off_rounded : Icons.groups_rounded,
              size: 56,
              color: muted,
            ),
            const SizedBox(height: 12),
            Text(
              isSearch ? 'Ничего не найдено' : 'Пока нет комнат',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSearch
                  ? 'Попробуйте изменить запрос.'
                  : 'Создайте первую — позовите других сыграть или просто пообщаться.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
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

class _RoomPreviewOverlay extends StatelessWidget {
  const _RoomPreviewOverlay({
    required this.room,
    required this.isParticipant,
    required this.originRect,
    required this.t,
    required this.onOpen,
    required this.onLeave,
    required this.onClose,
  });

  final RoomModel room;
  final bool isParticipant;
  final Rect originRect;
  final double t;
  final VoidCallback onOpen;
  final VoidCallback onLeave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final size = MediaQuery.of(context).size;
    final cat = roomCategoryById(room.category);

    const menuWidth = 240.0;
    final menuHeight = (isParticipant ? 2 : 1) * 48.0 + 56.0;
    const gap = 10.0;

    final scaledRectHeight = originRect.height * 1.04;
    double tileTop = originRect.top;
    double menuTop = tileTop + scaledRectHeight + gap;

    final bottomLimit = size.height - MediaQuery.of(context).padding.bottom - 12;
    if (menuTop + menuHeight > bottomLimit) {
      tileTop = bottomLimit - menuHeight - gap - scaledRectHeight;
      if (tileTop < MediaQuery.of(context).padding.top + 12) {
        tileTop = MediaQuery.of(context).padding.top + 12;
      }
      menuTop = tileTop + scaledRectHeight + gap;
    }

    double menuLeft = originRect.left;
    menuLeft = menuLeft.clamp(12.0, size.width - menuWidth - 12);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10 * t, sigmaY: 10 * t),
              child: Container(color: Colors.black.withOpacity(0.45 * t)),
            ),
          ),
        ),

        
        Positioned(
          left: originRect.left,
          top: tileTop,
          width: originRect.width,
          child: IgnorePointer(
            child: Transform.scale(
              scale: 1.0 + 0.04 * t,
              alignment: Alignment.center,
              child: Material(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: room.isClosed
                          ? scheme.onSurface.withOpacity(0.15)
                          : Theme.of(context).dividerColor,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(cat.emoji,
                            style: const TextStyle(fontSize: 22)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${cat.label} · ${room.occupancy}/${room.maxParticipants}'
                              '${isParticipant ? ' · вы внутри' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        
        Positioned(
          left: menuLeft,
          top: menuTop,
          width: menuWidth,
          child: Opacity(
            opacity: t,
            child: Transform.scale(
              scale: 0.9 + 0.1 * t,
              alignment: Alignment.topLeft,
              child: _PreviewMenu(
                isParticipant: isParticipant,
                isClosed: room.isClosed,
                onOpen: onOpen,
                onLeave: onLeave,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewMenu extends StatelessWidget {
  const _PreviewMenu({
    required this.isParticipant,
    required this.isClosed,
    required this.onOpen,
    required this.onLeave,
  });

  final bool isParticipant;
  final bool isClosed;
  final VoidCallback onOpen;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1F1F28) : Colors.white;
    final divider = isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.black.withOpacity(0.06);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.30),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PreviewMenuItem(
              icon: isParticipant
                  ? Icons.chat_bubble_outline_rounded
                  : Icons.login_rounded,
              label: isParticipant
                  ? 'Открыть чат'
                  : (isClosed ? 'Посмотреть' : 'Войти в комнату'),
              onTap: onOpen,
            ),
            if (isParticipant) ...[
              Container(height: 0.6, color: divider),
              _PreviewMenuItem(
                icon: Icons.logout_rounded,
                label: 'Покинуть комнату',
                destructive: true,
                onTap: onLeave,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PreviewMenuItem extends StatelessWidget {
  const _PreviewMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = destructive
        ? const Color(0xFFFF4D6D)
        : (isDark ? Colors.white : Colors.black87);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            Icon(icon, size: 19, color: color),
          ],
        ),
      ),
    );
  }
}
