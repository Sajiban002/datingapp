
import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/rooms/create_room_page.dart';
import 'package:dating_app/pages/rooms/room_chat_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/room_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RoomsListPage extends StatefulWidget {
  const RoomsListPage({super.key});

  @override
  State<RoomsListPage> createState() => _RoomsListPageState();
}

class _RoomsListPageState extends State<RoomsListPage> {
  final _rooms = RoomService();
  final _firestore = FirestoreService();

  String _category = 'all';
  bool _verifiedOnly = false;
  UserModel? _me;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  Future<void> _loadMe() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final me = await _firestore.getUserProfile(uid);
    if (!mounted) return;
    setState(() => _me = me);
  }

  void _openCreate() {
    if (_me == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateRoomPage(me: _me!)),
    );
  }

  Future<void> _openRoom(RoomModel room) async {
    if (_me == null) return;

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
      try {
        final result = await _rooms.join(room,
            userId: _me!.uid, userName: _me!.name ?? '');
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
          _buildFilters(),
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

  Widget _buildFilters() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('Все', 'all'),
                for (final c in roomCategories) ...[
                  const SizedBox(width: 6),
                  _chip('${c.emoji} ${c.label}', c.id),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _VerifiedToggle(
                value: _verifiedOnly,
                onChanged: (v) => setState(() => _verifiedOnly = v),
              ),
              const Spacer(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String id) {
    final isActive = _category == id;
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return GestureDetector(
      onTap: () => setState(() => _category = id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? scheme.onSurface : scheme.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isActive ? scheme.onSurface : dividerColor,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isActive ? scheme.surface : scheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    return StreamBuilder<List<RoomModel>>(
      stream: _rooms.watchRooms(
        verifiedOnlyFilter: _verifiedOnly,
        categoryId: _category == 'all' ? null : _category,
      ),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        final rooms = snap.data ?? [];
        if (rooms.isEmpty) {
          return const _EmptyState();
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
          itemCount: rooms.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _RoomTile(
            room: rooms[i],
            onTap: () => _openRoom(rooms[i]),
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
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: value ? AppColors.success.withOpacity(0.1) : scheme.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: value ? AppColors.success.withOpacity(0.4) : dividerColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              value
                  ? Icons.verified_rounded
                  : Icons.verified_outlined,
              size: 16,
              color: value ? AppColors.success : secondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Только верифицированные',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: value ? AppColors.success : secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.onTap});
  final RoomModel room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = roomCategoryById(room.category);
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final altSurface = scheme.surfaceContainerHighest;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final muted = scheme.onSurface.withOpacity(0.45);
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: dividerColor),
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
                      style: TextStyle(
                        fontSize: 12,
                        color: secondary,
                      ),
                    ),
                    if (room.lastMessage.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        room.lastMessage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                        ),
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
                        color: room.isFull
                            ? AppColors.error
                            : secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Icon(Icons.chevron_right_rounded,
                      size: 18, color: muted),
                ],
              ),
            ],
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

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
            Icon(Icons.groups_rounded, size: 56, color: muted),
            const SizedBox(height: 12),
            Text(
              'Пока нет комнат',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Создайте первую — позовите других сыграть или просто пообщаться.',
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
