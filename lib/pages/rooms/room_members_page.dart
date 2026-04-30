
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/user_info_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/room_service.dart';
import 'package:flutter/material.dart';

class RoomMembersPage extends StatefulWidget {
  const RoomMembersPage({super.key, required this.room, required this.me});

  final RoomModel room;
  final UserModel me;

  @override
  State<RoomMembersPage> createState() => _RoomMembersPageState();
}

class _RoomMembersPageState extends State<RoomMembersPage> {
  final _rooms = RoomService();
  final _firestore = FirestoreService();

  bool get _isOwner => widget.room.createdBy == widget.me.uid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Участники'),
      ),
      body: StreamBuilder<RoomModel>(
        stream: _rooms.watchRoom(widget.room.id),
        initialData: widget.room,
        builder: (context, snap) {
          final room = snap.data ?? widget.room;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              if (_isOwner && room.pendingRequests.isNotEmpty) ...[
                _SectionTitle(
                    title: 'Заявки',
                    trailing: '${room.pendingRequests.length}'),
                const SizedBox(height: 8),
                for (final uid in room.pendingRequests)
                  _PendingRequestTile(
                    uid: uid,
                    onApprove: () => _approve(uid),
                    onReject: () => _reject(uid),
                  ),
                const SizedBox(height: 20),
              ],
              _SectionTitle(
                  title: 'В комнате',
                  trailing:
                      '${room.participants.length}/${room.maxParticipants}'),
              const SizedBox(height: 8),
              for (final uid in room.participants)
                _MemberTile(
                  uid: uid,
                  isOwner: uid == room.createdBy,
                  canKick: _isOwner && uid != widget.me.uid,
                  onTap: () => _openProfile(uid),
                  onKick: () => _kick(uid),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openProfile(String uid) async {
    final user = await _firestore.getUserProfile(uid);
    if (user == null) return;
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserInfoPage(user: user)),
    );
  }

  Future<void> _approve(String uid) async {
    final user = await _firestore.getUserProfile(uid);
    try {
      await _rooms.approveJoinRequest(
        roomId: widget.room.id,
        userId: uid,
        userName: user?.name ?? 'Пользователь',
      );
    } catch (e) {
      if (mounted) _toast('Не удалось одобрить: $e');
    }
  }

  Future<void> _reject(String uid) async {
    try {
      await _rooms.rejectJoinRequest(roomId: widget.room.id, userId: uid);
    } catch (e) {
      if (mounted) _toast('Не удалось отклонить: $e');
    }
  }

  Future<void> _kick(String uid) async {
    final user = await _firestore.getUserProfile(uid);
    final name = user?.name ?? 'этого участника';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить из комнаты?'),
        content: Text('$name больше не сможет писать в эту комнату.'),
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
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _rooms.kickMember(
        roomId: widget.room.id,
        userId: uid,
        userName: user?.name ?? 'Пользователь',
      );
    } catch (e) {
      if (mounted) _toast('Не удалось удалить: $e');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            letterSpacing: 0.2,
          ),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
            ),
          ),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.uid,
    required this.isOwner,
    required this.canKick,
    required this.onTap,
    required this.onKick,
  });

  final String uid;
  final bool isOwner;
  final bool canKick;
  final VoidCallback onTap;
  final VoidCallback onKick;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snap) {
        UserModel? user;
        if (snap.hasData && snap.data!.exists) {
          user = UserModel.fromFirestore(snap.data!);
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  _Avatar(url: user?.mainPhoto),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                user?.name ?? 'Пользователь',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (user?.hasVerificationBadge == true) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.verified_rounded,
                                  size: 16,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary),
                            ],
                            if (isOwner) ...[
                              const SizedBox(width: 6),
                              const _OwnerBadge(),
                            ],
                          ],
                        ),
                        if (user?.city != null && user!.city!.isNotEmpty)
                          Text(
                            user.city!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withOpacity(0.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (canKick)
                    IconButton(
                      tooltip: 'Удалить',
                      onPressed: onKick,
                      icon: Icon(
                        Icons.person_remove_outlined,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PendingRequestTile extends StatelessWidget {
  const _PendingRequestTile({
    required this.uid,
    required this.onApprove,
    required this.onReject,
  });

  final String uid;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snap) {
        UserModel? user;
        if (snap.hasData && snap.data!.exists) {
          user = UserModel.fromFirestore(snap.data!);
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _Avatar(url: user?.mainPhoto),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    user?.name ?? 'Пользователь',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Отклонить',
                  onPressed: onReject,
                  icon: Icon(Icons.close,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.6)),
                ),
                IconButton(
                  tooltip: 'Одобрить',
                  onPressed: onApprove,
                  icon: Icon(Icons.check,
                      color: Theme.of(context).colorScheme.primary),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (url == null || url!.isEmpty) {
      return CircleAvatar(
        radius: 22,
        backgroundColor: scheme.surface,
        child: Icon(
          Icons.person_outline,
          color: scheme.onSurface.withOpacity(0.5),
        ),
      );
    }
    return CircleAvatar(
      radius: 22,
      backgroundImage: NetworkImage(url!),
      onBackgroundImageError: (_, __) {},
      backgroundColor: scheme.surface,
    );
  }
}

class _OwnerBadge extends StatelessWidget {
  const _OwnerBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'создатель',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
