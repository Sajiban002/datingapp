
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  final _moderationSvc = ModerationService();
  final _firestoreSvc = FirestoreService();

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  final Map<String, UserModel> _profileCache = {};

  Future<List<UserModel>> _loadProfiles(Set<String> uids) async {
    final List<UserModel> result = [];
    final missing = <String>[];
    for (final uid in uids) {
      final cached = _profileCache[uid];
      if (cached != null) {
        result.add(cached);
      } else {
        missing.add(uid);
      }
    }
    for (var i = 0; i < missing.length; i += 30) {
      final chunk = missing.sublist(
        i,
        i + 30 > missing.length ? missing.length : i + 30,
      );
      for (final uid in chunk) {
        final p = await _firestoreSvc.getUserProfile(uid);
        if (p != null) {
          _profileCache[uid] = p;
          result.add(p);
        }
      }
    }
    result.sort((a, b) =>
        (a.name ?? '').toLowerCase().compareTo((b.name ?? '').toLowerCase()));
    return result;
  }

  Future<void> _unblock(UserModel u) async {
    if (_myUid.isEmpty) return;
    try {
      await _moderationSvc.unblockUser(myUid: _myUid, otherUid: u.uid);
      _profileCache.remove(u.uid);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${u.name ?? "Пользователь"} разблокирован(а)'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Ошибка: $e'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Заблокированные'),
      ),
      body: _myUid.isEmpty
          ? const Center(child: Text('Не вошли в аккаунт'))
          : StreamBuilder<Set<String>>(
              stream: _moderationSvc.watchBlockedUids(_myUid),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final uids = snap.data ?? const <String>{};
                if (uids.isEmpty) {
                  return _buildEmpty(scheme);
                }
                return FutureBuilder<List<UserModel>>(
                  future: _loadProfiles(uids),
                  builder: (context, profSnap) {
                    if (!profSnap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final users = profSnap.data!;
                    if (users.isEmpty) return _buildEmpty(scheme);
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: users.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: scheme.outline.withOpacity(0.15),
                      ),
                      itemBuilder: (_, i) => _row(users[i], scheme),
                    );
                  },
                );
              },
            ),
    );
  }

  Widget _buildEmpty(ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.block_rounded,
                size: 64, color: scheme.onSurface.withOpacity(0.25)),
            const SizedBox(height: 14),
            Text(
              'Никого не заблокировано',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Когда вы заблокируете кого-то, он появится здесь.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: scheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(UserModel u, ColorScheme scheme) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: scheme.surfaceContainerHighest,
        backgroundImage:
            (u.avatarUrl != null && u.avatarUrl!.isNotEmpty)
                ? NetworkImage(u.avatarUrl!)
                : null,
        child: (u.avatarUrl == null || u.avatarUrl!.isEmpty)
            ? Icon(Icons.person, color: scheme.onSurface.withOpacity(0.5))
            : null,
      ),
      title: Text(u.name ?? 'Пользователь'),
      subtitle: u.username != null && u.username!.isNotEmpty
          ? Text('@${u.username}')
          : null,
      trailing: TextButton.icon(
        onPressed: () => _unblock(u),
        icon: const Icon(Icons.lock_open_rounded, size: 18),
        label: const Text('Разблокировать'),
      ),
    );
  }
}
