import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Мониторинг авто-модерации изображений (computer vision / SafeSearch).
/// Показывает поток заблокированных загрузок: кто, что, когда, был ли бан.
class AdminModerationPanel extends StatelessWidget {
  const AdminModerationPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection('moderation_logs')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots();

    return Container(
      color: AppColors.background,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.brand));
          }
          final docs = snap.data?.docs ?? const [];
          final bans = docs.where((d) => d.data()['banned'] == true).length;

          return Column(
            children: [
              _StatsBar(total: docs.length, bans: bans),
              const Divider(height: 1, color: AppColors.border),
              Expanded(
                child: docs.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Заблокированных загрузок пока нет',
                            style:
                                TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: docs.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 8),
                        itemBuilder: (_, i) =>
                            _LogTile(data: docs[i].data()),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.total, required this.bans});
  final int total;
  final int bans;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          _stat('Заблокировано', '$total', AppColors.brand),
          const SizedBox(width: 12),
          _stat('Автобанов', '$bans', AppColors.error),
          const Spacer(),
          const Icon(Icons.visibility_rounded,
              size: 16, color: AppColors.textMuted),
          const SizedBox(width: 6),
          const Text('Cloud Vision',
              style:
                  TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color)),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.data});
  final Map<String, dynamic> data;

  static const _categoryRu = {
    'adult': 'Порнография',
    'racy': 'Откровенное',
    'violence': 'Насилие',
    'medical': 'Шок-контент',
  };

  @override
  Widget build(BuildContext context) {
    final uid = (data['uid'] as String?) ?? '—';
    final source = (data['source'] as String?) ?? '—';
    final category = data['category'] as String?;
    final banned = data['banned'] == true;
    final ts = data['createdAt'];
    final when = ts is Timestamp ? _fmt(ts.toDate()) : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.error.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.block_rounded,
                color: AppColors.error, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _categoryRu[category] ?? 'Запрещено',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _chip(source == 'server' ? 'сервер' : 'клиент',
                        AppColors.brand),
                    if (banned) ...[
                      const SizedBox(width: 6),
                      _chip('бан 48ч', AppColors.error),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text('UID: $uid',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        color: AppColors.textSecondary),
                    overflow: TextOverflow.ellipsis),
                if (when.isNotEmpty)
                  Text(when,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color)),
    );
  }

  String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
