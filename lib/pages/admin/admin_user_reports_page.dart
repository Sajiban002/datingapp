import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AdminUserReportsPage extends StatefulWidget {
  const AdminUserReportsPage({super.key, required this.userId});
  final String userId;

  @override
  State<AdminUserReportsPage> createState() => _AdminUserReportsPageState();
}

class _AdminUserReportsPageState extends State<AdminUserReportsPage>
    with SingleTickerProviderStateMixin {
  final _moderation = ModerationService();
  late final TabController _tab;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _againstStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _byStream;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _againstStream = _moderation.watchReportsAgainst(widget.userId);
    _byStream = _moderation.watchReportsBy(widget.userId);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Профиль и жалобы'),
        backgroundColor: AppColors.surface,
        surfaceTintColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: AppColors.surface,
            child: TabBar(
              controller: _tab,
              indicatorColor: AppColors.brand,
              indicatorWeight: 2.5,
              labelColor: AppColors.textPrimary,
              unselectedLabelColor: AppColors.textSecondary,
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              tabs: const [
                Tab(
                  icon: Icon(Icons.report_gmailerrorred_rounded, size: 18),
                  text: 'На него',
                ),
                Tab(
                  icon: Icon(Icons.outgoing_mail, size: 18),
                  text: 'От него',
                ),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          _UserHeader(userId: widget.userId),
          const Divider(height: 1, color: AppColors.divider),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                _ReportsList(
                  emptyText: 'На этого пользователя ещё никто не жаловался',
                  stream: _againstStream,
                  showPartyAs: PartyMode.reporter,
                ),
                _ReportsList(
                  emptyText: 'Этот пользователь не отправлял жалоб',
                  stream: _byStream,
                  showPartyAs: PartyMode.reported,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserHeader extends StatelessWidget {
  const _UserHeader({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final name = (data?['name'] as String?) ?? 'Неизвестный';
        final username = data?['username'] as String?;
        final age = data?['age'] ?? 0;
        final avatarUrl = data?['avatarUrl'] as String?;
        final isVerified = data?['isVerified'] == true;

        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surfaceAlt,
                      border: Border.all(color: AppColors.border),
                      image: (avatarUrl != null && avatarUrl.isNotEmpty)
                          ? DecorationImage(
                              image: NetworkImage(avatarUrl),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: (avatarUrl == null || avatarUrl.isEmpty)
                        ? const Icon(Icons.person_rounded,
                            color: AppColors.textMuted, size: 28)
                        : null,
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
                                name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isVerified) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.verified_rounded,
                                  size: 16, color: AppColors.info),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (username != null && username.isNotEmpty)
                              '@$username',
                            if (age != 0) '$age лет',
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          'ID: $userId',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _StatRow(userId: userId),
            ],
          ),
        );
      },
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;

    Future<int> count(Query<Map<String, dynamic>> q) async {
      try {
        final agg = await q.count().get();
        return agg.count ?? 0;
      } catch (_) {
        final snap = await q.get();
        return snap.size;
      }
    }

    return FutureBuilder<List<int>>(
      future: Future.wait([
        count(db.collection('reports').where('reportedUid', isEqualTo: userId)),
        count(db.collection('reports').where('reporterUid', isEqualTo: userId)),
        count(db
            .collection('reports')
            .where('reportedUid', isEqualTo: userId)
            .where('status', isEqualTo: 'pending')),
      ]),
      builder: (context, snap) {
        final against = snap.data?[0] ?? 0;
        final by = snap.data?[1] ?? 0;
        final pending = snap.data?[2] ?? 0;

        return Row(
          children: [
            Expanded(
              child: _StatPill(
                label: 'На него',
                value: '$against',
                color: AppColors.error,
                icon: Icons.report_rounded,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatPill(
                label: 'От него',
                value: '$by',
                color: AppColors.info,
                icon: Icons.outgoing_mail,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatPill(
                label: 'Ожидают',
                value: '$pending',
                color: AppColors.warning,
                icon: Icons.hourglass_empty_rounded,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: color,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum PartyMode {
  reporter,

  reported,
}

class _ReportsList extends StatelessWidget {
  const _ReportsList({
    required this.stream,
    required this.emptyText,
    required this.showPartyAs,
  });
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final String emptyText;
  final PartyMode showPartyAs;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Ошибка: ${snap.error}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.inbox_outlined,
                      size: 48, color: AppColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 13.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) =>
              ReportCard(doc: docs[i], showPartyAs: showPartyAs),
        );
      },
    );
  }
}

class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.doc,
    required this.showPartyAs,
    this.onUserTap,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final PartyMode showPartyAs;

  final void Function(String uid)? onUserTap;

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final reason = (data['reason'] as String?) ?? 'other';
    final comment = data['comment'] as String?;
    final status = (data['status'] as String?) ?? 'pending';
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();
    final reporterUid = (data['reporterUid'] as String?) ?? '';
    final reportedUid = (data['reportedUid'] as String?) ?? '';

    final partyUid =
        showPartyAs == PartyMode.reporter ? reporterUid : reportedUid;
    final partyLabel =
        showPartyAs == PartyMode.reporter ? 'Пожаловался' : 'Жалуется на';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ReportStatusPill(status: status),
                const Spacer(),
                if (createdAt != null)
                  Text(
                    _formatDate(createdAt),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.brandSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _reasonLabel(reason),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brandDark,
                ),
              ),
            ),
            if (comment != null && comment.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  comment,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _PartyTile(
              label: partyLabel,
              uid: partyUid,
              onTap: onUserTap == null ? null : () => onUserTap!(partyUid),
            ),
            const SizedBox(height: 10),
            _ActionRow(reportId: doc.id, status: status),
          ],
        ),
      ),
    );
  }

  static String _reasonLabel(String raw) {
    for (final r in ReportReason.values) {
      if (r.raw == raw) return r.displayName;
    }
    return raw;
  }

  static String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'только что';
    if (diff.inHours < 1) return '${diff.inMinutes} мин назад';
    if (diff.inDays < 1) return '${diff.inHours} ч назад';
    if (diff.inDays < 7) return '${diff.inDays} д назад';
    return '${date.day.toString().padLeft(2, '0')}.'
        '${date.month.toString().padLeft(2, '0')}.${date.year}';
  }
}

class _PartyTile extends StatelessWidget {
  const _PartyTile({
    required this.label,
    required this.uid,
    this.onTap,
  });
  final String label;
  final String uid;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: uid.isEmpty
          ? null
          : FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final name = (data?['name'] as String?) ?? 'Неизвестно';
        final avatar = data?['avatarUrl'] as String?;
        final username = data?['username'] as String?;

        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surfaceAlt,
                    border: Border.all(color: AppColors.border),
                    image: (avatar != null && avatar.isNotEmpty)
                        ? DecorationImage(
                            image: NetworkImage(avatar),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: (avatar == null || avatar.isEmpty)
                      ? const Icon(Icons.person_rounded,
                          color: AppColors.textMuted, size: 20)
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                          letterSpacing: 0.3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (username != null && username.isNotEmpty)
                        Text(
                          '@$username',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onTap != null)
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.textMuted),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.reportId, required this.status});
  final String reportId;
  final String status;

  @override
  Widget build(BuildContext context) {
    final mod = ModerationService();
    Future<void> set(String s) async {
      try {
        await mod.setReportStatus(reportId: reportId, status: s);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(s == 'reviewed' ? 'Отмечено как обработано' : 'Отклонено'),
          behavior: SnackBarBehavior.floating,
        ));
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Ошибка: $e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ));
      }
    }

    return Row(
      children: [
        if (status != 'reviewed')
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => set('reviewed'),
              icon: const Icon(Icons.check_rounded, size: 16),
              label: const Text('Обработана'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.success,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        if (status != 'reviewed' && status != 'dismissed')
          const SizedBox(width: 8),
        if (status != 'dismissed')
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => set('dismissed'),
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('Отклонить'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        if (status == 'reviewed' || status == 'dismissed')
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => set('pending'),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Вернуть в работу'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.warning,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ReportStatusPill extends StatelessWidget {
  const ReportStatusPill({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    late final Color color;
    late final IconData icon;
    late final String text;
    switch (status) {
      case 'pending':
        color = AppColors.warning;
        icon = Icons.hourglass_empty_rounded;
        text = 'Ожидает';
        break;
      case 'reviewed':
        color = AppColors.success;
        icon = Icons.check_circle_rounded;
        text = 'Обработана';
        break;
      case 'dismissed':
        color = AppColors.textMuted;
        icon = Icons.do_disturb_alt_rounded;
        text = 'Отклонена';
        break;
      default:
        color = AppColors.textMuted;
        icon = Icons.help_outline_rounded;
        text = status;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
