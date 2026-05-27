import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/pages/admin/admin_user_reports_page.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AdminReportsPanel extends StatefulWidget {
  const AdminReportsPanel({super.key});

  @override
  State<AdminReportsPanel> createState() => _AdminReportsPanelState();
}

class _AdminReportsPanelState extends State<AdminReportsPanel> {
  final _moderation = ModerationService();
  String _selectedFilter = 'pending';
  late Stream<QuerySnapshot<Map<String, dynamic>>> _reportsStream;

  @override
  void initState() {
    super.initState();
    _reportsStream = _moderation.watchReports(status: _selectedFilter);
  }

  void _setFilter(String value) {
    if (_selectedFilter == value) return;
    setState(() {
      _selectedFilter = value;
      _reportsStream = _moderation.watchReports(status: value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _buildFilterChips(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: scheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _filterChip('Ожидают', 'pending'),
            const SizedBox(width: 8),
            _filterChip('Обработано', 'reviewed'),
            const SizedBox(width: 8),
            _filterChip('Отклонено', 'dismissed'),
            const SizedBox(width: 8),
            _filterChip('Все', 'all'),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    return GestureDetector(
      onTap: () => _setFilter(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? scheme.onSurface : scheme.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? scheme.onSurface : dividerColor,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isSelected ? scheme.surface : scheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _reportsStream,
      builder: (context, snap) {
        if (snap.hasError) {
          
          print('[AdminReportsPanel] stream error: ${snap.error}');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.error_outline_rounded,
                      color: AppColors.error, size: 36),
                  SizedBox(height: 10),
                  Text(
                    'Не удалось загрузить жалобы',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Попробуйте обновить страницу позже.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                ],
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.inbox_outlined,
                    size: 56, color: AppColors.textMuted),
                const SizedBox(height: 12),
                Text(
                  _emptyText(_selectedFilter),
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _ReportCardWithBoth(
            doc: docs[i],
            onUserTap: _openUserDetails,
          ),
        );
      },
    );
  }

  String _emptyText(String filter) {
    switch (filter) {
      case 'pending':
        return 'Ожидающих жалоб нет';
      case 'reviewed':
        return 'Обработанных жалоб нет';
      case 'dismissed':
        return 'Отклонённых жалоб нет';
      default:
        return 'Жалоб пока нет';
    }
  }

  void _openUserDetails(String uid) {
    if (uid.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminUserReportsPage(userId: uid),
      ),
    );
  }
}

class _ReportCardWithBoth extends StatelessWidget {
  const _ReportCardWithBoth({
    required this.doc,
    required this.onUserTap,
  });
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final void Function(String uid) onUserTap;

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final reason = (data['reason'] as String?) ?? 'other';
    final comment = data['comment'] as String?;
    final status = (data['status'] as String?) ?? 'pending';
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();
    final reporterUid = (data['reporterUid'] as String?) ?? '';
    final reportedUid = (data['reportedUid'] as String?) ?? '';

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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _MiniUser(
                    uid: reporterUid,
                    label: 'Репортёр',
                    onTap: () => onUserTap(reporterUid),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 18),
                  child: Icon(Icons.east_rounded,
                      color: AppColors.textMuted, size: 18),
                ),
                Expanded(
                  child: _MiniUser(
                    uid: reportedUid,
                    label: 'Жалоба на',
                    accent: AppColors.error,
                    onTap: () => onUserTap(reportedUid),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _ActionRowInline(reportId: doc.id, status: status),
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

class _MiniUser extends StatelessWidget {
  const _MiniUser({
    required this.uid,
    required this.label,
    required this.onTap,
    this.accent,
  });
  final String uid;
  final String label;
  final VoidCallback onTap;
  final Color? accent;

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
        final color = accent ?? AppColors.info;

        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    color: color,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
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
                              color: AppColors.textMuted, size: 18)
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 13,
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
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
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
}

class _ActionRowInline extends StatelessWidget {
  const _ActionRowInline({required this.reportId, required this.status});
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
          content: Text(s == 'reviewed'
              ? 'Отмечено как обработано'
              : s == 'dismissed'
                  ? 'Отклонено'
                  : 'Возвращено в работу'),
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
        if (status == 'pending') ...[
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
          const SizedBox(width: 8),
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
        ] else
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
