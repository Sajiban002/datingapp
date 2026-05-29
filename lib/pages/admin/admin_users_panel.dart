import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/subscription_service.dart';
import 'package:dating_app/services/username_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AdminUsersPanel extends StatefulWidget {
  const AdminUsersPanel({super.key});

  @override
  State<AdminUsersPanel> createState() => _AdminUsersPanelState();
}

class _AdminUsersPanelState extends State<AdminUsersPanel> {
  final _searchCtrl = TextEditingController();
  final _usernameSvc = UsernameService();

  Timer? _debounce;
  String _query = '';
  bool _searching = false;
  List<UserModel> _results = const [];
  int _runId = 0;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onTextChanged);
    _loadLatest();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.removeListener(_onTextChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLatest() async {
    final id = ++_runId;
    setState(() => _searching = true);
    try {
      final snap =
          await FirebaseFirestore.instance.collection('users').limit(50).get();
      if (!mounted || id != _runId) return;
      final list = snap.docs.map(UserModel.fromFirestore).toList();
      list.sort((a, b) {
        final ad = a.createdAt;
        final bd = b.createdAt;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return bd.compareTo(ad);
      });
      setState(() {
        _results = list;
        _searching = false;
      });
    } catch (e, st) {
      AppLogger.e('AdminUsers', 'loadLatest failed', error: e, stackTrace: st);
      if (!mounted || id != _runId) return;
      setState(() => _searching = false);
    }
  }

  void _onTextChanged() {
    final raw = _searchCtrl.text;
    final q = UsernameService.normalize(raw).toLowerCase();
    if (q.isEmpty && _query.isNotEmpty) {
      _debounce?.cancel();
      setState(() => _query = '');
      _loadLatest();
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      if (q == _query) return;
      setState(() => _query = q);
      _runSearch(q);
    });
  }

  Future<void> _runSearch(String q) async {
    if (q.isEmpty) {
      _loadLatest();
      return;
    }
    final id = ++_runId;
    setState(() => _searching = true);
    try {
      final res = await _usernameSvc.searchByUsername(q, limit: 50);
      if (!mounted || id != _runId) return;
      setState(() {
        _results = res;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || id != _runId) return;
      setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildSearchBar(),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: AppColors.surface,
      child: TextField(
        controller: _searchCtrl,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Поиск по нику или имени',
          hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          prefixIcon:
              const Icon(Icons.search_rounded, color: AppColors.textMuted),
          suffixIcon: _searchCtrl.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear_rounded,
                      color: AppColors.textMuted, size: 18),
                  onPressed: () => _searchCtrl.clear(),
                ),
          filled: true,
          fillColor: AppColors.surfaceAlt,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_searching && _results.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brand),
      );
    }
    if (_results.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Ничего не найдено',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final u = _results[i];
        return _UserRow(
          user: u,
          onOpen: () => _openDetail(u),
        );
      },
    );
  }

  Future<void> _openDetail(UserModel u) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AdminUserDetailPage(uid: u.uid)),
    );
    if (_query.isEmpty) {
      _loadLatest();
    } else {
      _runSearch(_query);
    }
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onOpen});

  final UserModel user;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final hasAvatar = (user.avatarUrl ?? '').isNotEmpty;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.surfaceAlt,
                backgroundImage:
                    hasAvatar ? NetworkImage(user.avatarUrl!) : null,
                child: hasAvatar
                    ? null
                    : const Icon(Icons.person,
                        color: AppColors.textMuted, size: 22),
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
                            user.name ?? 'Без имени',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (user.isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded,
                              color: AppColors.brand, size: 14),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.username != null && user.username!.isNotEmpty
                          ? '@${user.username!}'
                          : user.uid,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminUserDetailPage extends StatefulWidget {
  const AdminUserDetailPage({super.key, required this.uid});

  final String uid;

  @override
  State<AdminUserDetailPage> createState() => _AdminUserDetailPageState();
}

class _AdminUserDetailPageState extends State<AdminUserDetailPage> {
  final _moderation = ModerationService();

  UserModel? _user;
  bool _loading = true;
  String? _error;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _userDocStream;

  @override
  void initState() {
    super.initState();
    _userDocStream = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.uid)
        .snapshots();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .get();
      if (!snap.exists) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Пользователь не найден';
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _user = UserModel.fromFirestore(snap);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _wipeField(
    String field, {
    required String confirmMessage,
    required String successMessage,
    dynamic newValue = '',
  }) async {
    final ok = await _confirm(
      title: 'Подтверждение',
      message: confirmMessage,
      destructive: true,
    );
    if (!ok) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .update({field: newValue});
      _toast(successMessage);
      _load();
    } catch (e) {
      _toast('Не удалось: $e', isError: true);
    }
  }

  Future<void> _ban() async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Бан на 48 часов'),
        content: TextField(
          controller: reasonCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Причина (видна пользователю)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, reasonCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Забанить'),
          ),
        ],
      ),
    );
    if (reason == null) return;

    try {
      final until = DateTime.now().add(const Duration(days: 2));
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .update({
        'bannedUntil': Timestamp.fromDate(until),
        'banReason': reason.isEmpty ? 'Нарушение правил сообщества' : reason,
      });
      await FirebaseFirestore.instance.collection('notifications').add({
        'userId': widget.uid,
        'kind': 'banned',
        'title': 'Spark',
        'body': 'Ваш аккаунт заблокирован на 48 часов модератором. '
            'Причина: ${reason.isEmpty ? "нарушение правил" : reason}.',
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _toast('Пользователь забанен на 48 часов');
      _load();
    } catch (e) {
      _toast('Не удалось забанить: $e', isError: true);
    }
  }

  Future<void> _resetSwipes() async {
    final ok = await _confirm(
      title: 'Сбросить свайпы?',
      message:
          'Все ранее просмотренные карточки пользователя снова появятся в ленте. '
          'Также отменятся его pending-заявки.',
      destructive: true,
    );
    if (!ok) return;

    try {
      final fs = FirebaseFirestore.instance;

      final swipes = await fs
          .collection('users')
          .doc(widget.uid)
          .collection('swipes')
          .get();
      int deleted = 0;
      for (var i = 0; i < swipes.docs.length; i += 400) {
        final end =
            (i + 400 < swipes.docs.length) ? i + 400 : swipes.docs.length;
        final batch = fs.batch();
        for (var j = i; j < end; j++) {
          batch.delete(swipes.docs[j].reference);
        }
        await batch.commit();
        deleted += end - i;
      }

      final pending = await fs
          .collection('like_requests')
          .where('senderId', isEqualTo: widget.uid)
          .where('status', isEqualTo: 'pending')
          .get();
      int cancelled = 0;
      for (var i = 0; i < pending.docs.length; i += 400) {
        final end =
            (i + 400 < pending.docs.length) ? i + 400 : pending.docs.length;
        final batch = fs.batch();
        for (var j = i; j < end; j++) {
          batch.delete(pending.docs[j].reference);
        }
        await batch.commit();
        cancelled += end - i;
      }

      _toast('Сброшено: $deleted свайпов, $cancelled заявок');
    } catch (e) {
      _toast('Не удалось: $e', isError: true);
    }
  }

  Future<void> _unban() async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.uid)
          .update({
        'bannedUntil': FieldValue.delete(),
        'banReason': FieldValue.delete(),
      });
      _toast('Бан снят');
      _load();
    } catch (e) {
      _toast('Не удалось снять бан: $e', isError: true);
    }
  }

  Future<void> _report() async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null) {
      _toast('Не авторизован', isError: true);
      return;
    }
    final reason = await showDialog<ReportReason?>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Причина жалобы'),
        children: [
          for (final r in ReportReason.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r),
              child: Text(r.displayName),
            ),
        ],
      ),
    );
    if (reason == null) return;

    try {
      await _moderation.reportUser(
        reporterUid: me,
        reportedUid: widget.uid,
        reason: reason,
        comment: 'Жалоба создана модератором',
      );
      _toast('Жалоба зарегистрирована');
    } catch (e) {
      _toast('Не удалось создать жалобу: $e', isError: true);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: destructive ? AppColors.error : AppColors.brand,
              foregroundColor: Colors.white,
            ),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Профиль пользователя'),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brand),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    final u = _user!;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(u),
          const SizedBox(height: 16),
          _buildInfoCard(u),
          const SizedBox(height: 16),
          if ((u.photoAlbum ?? []).isNotEmpty) _buildAlbum(u),
          const SizedBox(height: 16),
          _buildBanStatusCard(),
          const SizedBox(height: 16),
          _buildSubscriptionCard(),
          const SizedBox(height: 16),
          _buildActions(u),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildHeader(UserModel u) {
    final cover = u.coverImageUrl ?? '';
    final avatar = u.avatarUrl ?? '';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            image: cover.isNotEmpty
                ? DecorationImage(image: NetworkImage(cover), fit: BoxFit.cover)
                : null,
          ),
        ),
        Positioned(
          left: 16,
          bottom: -36,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.background, width: 4),
            ),
            child: CircleAvatar(
              radius: 36,
              backgroundColor: AppColors.surfaceAlt,
              backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
              child: avatar.isEmpty
                  ? const Icon(Icons.person,
                      color: AppColors.textMuted, size: 36)
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard(UserModel u) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 44, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    u.nameAndAge,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (u.isVerified) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.verified_rounded,
                      color: AppColors.brand, size: 18),
                ],
              ],
            ),
            if ((u.username ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '@${u.username!}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            _infoRow(Icons.fingerprint, 'UID', u.uid),
            if ((u.city ?? '').isNotEmpty)
              _infoRow(Icons.place_outlined, 'Город', u.city!),
            if ((u.about ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                u.about!,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: AppColors.textMuted),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textPrimary,
                fontFamily: 'monospace',
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlbum(UserModel u) {
    final photos = u.photoAlbum!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Альбом',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemCount: photos.length,
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                photos[i],
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppColors.surfaceAlt,
                  child: const Icon(Icons.broken_image_rounded,
                      color: AppColors.textMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanStatusCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _userDocStream,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final data = snap.data!.data();
        if (data == null) return const SizedBox.shrink();
        final bannedUntilRaw = data['bannedUntil'];
        if (bannedUntilRaw is! Timestamp) return const SizedBox.shrink();
        final until = bannedUntilRaw.toDate();
        if (until.isBefore(DateTime.now())) return const SizedBox.shrink();
        final reason = (data['banReason'] as String?) ?? '';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.error.withOpacity(0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.block_rounded,
                    color: AppColors.error, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Забанен до ${_fmt(until)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                      if (reason.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            reason,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSubscriptionCard() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _userDocStream,
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.data() == null) {
          return const SizedBox.shrink();
        }
        final data = snap.data!.data()!;
        final tier =
            SubscriptionTierX.fromRaw(data['subscriptionTier'] as String?);
        final until = (data['subscriptionUntil'] as Timestamp?)?.toDate();
        final active = tier != SubscriptionTier.free &&
            (until == null || until.isAfter(DateTime.now()));
        final effective = active ? tier : SubscriptionTier.free;

        Color tierColor;
        switch (effective) {
          case SubscriptionTier.pro:
            tierColor = const Color(0xFFFFC042);
            break;
          case SubscriptionTier.plus:
            tierColor = const Color(0xFF8E7BFF);
            break;
          case SubscriptionTier.free:
            tierColor = AppColors.textMuted;
            break;
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.workspace_premium_rounded,
                        size: 18, color: tierColor),
                    const SizedBox(width: 8),
                    const Text(
                      'Подписка',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tierColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        effective.label.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: tierColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  active && until != null
                      ? 'Действует до ${_fmt(until)}'
                      : 'Бесплатный уровень',
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _actionChip(
                      icon: Icons.add_rounded,
                      label: 'Выдать Plus',
                      onTap: () => _grantTier(SubscriptionTier.plus),
                    ),
                    _actionChip(
                      icon: Icons.star_rounded,
                      label: 'Выдать Pro',
                      onTap: () => _grantTier(SubscriptionTier.pro),
                    ),
                    if (active)
                      _actionChip(
                        icon: Icons.cancel_rounded,
                        label: 'Снять подписку',
                        destructive: true,
                        onTap: _revokeTier,
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _grantTier(SubscriptionTier tier) async {
    final months = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Выдать ${tier.label}: на сколько?'),
        children: [
          for (final m in const [1, 3, 6, 12])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text('$m мес.'),
            ),
        ],
      ),
    );
    if (months == null) return;
    try {
      final until = await SubscriptionService.instance
          .activate(tier: tier, months: months, uid: widget.uid);
      _toast('${tier.label} выдан до ${_fmt(until)}');
      _load();
    } catch (e) {
      _toast('Не удалось выдать подписку: $e', isError: true);
    }
  }

  Future<void> _revokeTier() async {
    final ok = await _confirm(
      title: 'Снять подписку?',
      message: 'Пользователь вернётся на бесплатный уровень.',
      destructive: true,
    );
    if (!ok) return;
    try {
      await SubscriptionService.instance.cancel(uid: widget.uid);
      _toast('Подписка снята');
      _load();
    } catch (e) {
      _toast('Не удалось: $e', isError: true);
    }
  }

  String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Widget _buildActions(UserModel u) {
    final hasAvatar = (u.avatarUrl ?? '').isNotEmpty;
    final hasCover = (u.coverImageUrl ?? '').isNotEmpty;
    final hasAlbum = (u.photoAlbum ?? []).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Действия модератора',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _actionChip(
                icon: Icons.person_off_rounded,
                label: 'Сбросить аватар',
                onTap: !hasAvatar
                    ? null
                    : () => _wipeField(
                          'avatarUrl',
                          confirmMessage:
                              'Удалить аватарку? Поставится дефолтное изображение.',
                          successMessage: 'Аватар сброшен',
                        ),
              ),
              _actionChip(
                icon: Icons.image_not_supported_rounded,
                label: 'Сбросить шапку',
                onTap: !hasCover
                    ? null
                    : () => _wipeField(
                          'coverImageUrl',
                          confirmMessage:
                              'Удалить шапку профиля? Останется дефолтная.',
                          successMessage: 'Шапка сброшена',
                        ),
              ),
              _actionChip(
                icon: Icons.photo_library_outlined,
                label: 'Очистить альбом',
                onTap: !hasAlbum
                    ? null
                    : () => _wipeField(
                          'photoAlbum',
                          confirmMessage:
                              'Удалить все фото из альбома пользователя?',
                          successMessage: 'Альбом очищен',
                          newValue: <String>[],
                        ),
              ),
              _actionChip(
                icon: Icons.refresh_rounded,
                label: 'Сбросить свайпы',
                onTap: _resetSwipes,
              ),
              _actionChip(
                icon: Icons.flag_outlined,
                label: 'Подать жалобу',
                onTap: _report,
              ),
              _actionChip(
                icon: Icons.block_rounded,
                label: 'Бан на 48 ч',
                destructive: true,
                onTap: _ban,
              ),
              _actionChip(
                icon: Icons.lock_open_rounded,
                label: 'Снять бан',
                onTap: _unban,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionChip({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    bool destructive = false,
  }) {
    final color = destructive ? AppColors.error : AppColors.textPrimary;
    final disabled = onTap == null;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color:
              destructive ? AppColors.error.withOpacity(0.4) : AppColors.border,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 16, color: disabled ? AppColors.textMuted : color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: disabled ? AppColors.textMuted : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
