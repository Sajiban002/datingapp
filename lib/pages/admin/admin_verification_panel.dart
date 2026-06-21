import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/services/verification_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:flutter/material.dart';

class AdminVerificationPanel extends StatefulWidget {
  const AdminVerificationPanel({super.key});

  @override
  State<AdminVerificationPanel> createState() => _AdminVerificationPanelState();
}

class _AdminVerificationPanelState extends State<AdminVerificationPanel> {
  final _service = VerificationService();

  
  String _selectedStatus = 'pending';

  
  String? _selectedMode;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _modeCountsStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _verificationStream;

  static const String _tag = 'AdminVerificationPanel';

  @override
  void initState() {
    super.initState();
    _rebuildStreams();
  }

  void _rebuildStreams() {
    Query<Map<String, dynamic>> countQuery =
        FirebaseFirestore.instance.collection('verification_requests');
    Query<Map<String, dynamic>> listQuery = countQuery;

    if (_selectedStatus != 'all') {
      countQuery = countQuery.where('status', isEqualTo: _selectedStatus);
      listQuery = listQuery.where('status', isEqualTo: _selectedStatus);
    }

    _modeCountsStream = countQuery.snapshots();
    _verificationStream =
        listQuery.orderBy('submittedAt', descending: true).snapshots();
  }

  void _setStatus(String value) {
    if (_selectedStatus == value) return;
    setState(() {
      _selectedStatus = value;
      _rebuildStreams();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      child: Column(
        children: [
          _buildFilters(),
          Expanded(child: _buildVerificationList()),
        ],
      ),
    );
  }

  

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('Ожидают', 'pending',
                    icon: Icons.hourglass_empty_rounded),
                const SizedBox(width: 8),
                _filterChip('Одобрено', 'approved',
                    icon: Icons.check_circle_rounded),
                const SizedBox(width: 8),
                _filterChip('Отклонено', 'rejected',
                    icon: Icons.cancel_rounded),
                const SizedBox(width: 8),
                _filterChip('Все статусы', 'all', icon: Icons.list_rounded),
              ],
            ),
          ),
          const SizedBox(height: 10),
          
          _buildModeSegmented(),
        ],
      ),
    );
  }

  
  
  Widget _buildModeSegmented() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _modeCountsStream,
      builder: (context, snap) {
        int total = 0, ai = 0, manual = 0;
        if (snap.hasData) {
          for (final d in snap.data!.docs) {
            total++;
            if (d.data()['mode'] == 'auto') {
              ai++;
            } else {
              manual++;
            }
          }
        }

        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(children: [
            Expanded(
                child: _modeSegment(
                    label: 'Все',
                    value: null,
                    count: total,
                    icon: Icons.dynamic_feed_rounded,
                    activeColor: AppColors.textPrimary)),
            Expanded(
                child: _modeSegment(
                    label: 'Ручная',
                    value: 'manual',
                    count: manual,
                    icon: Icons.person_rounded,
                    activeColor: const Color(0xFF8B5CF6))),
            Expanded(
                child: _modeSegment(
                    label: 'ИИ',
                    value: 'auto',
                    count: ai,
                    icon: Icons.smart_toy_rounded,
                    activeColor: AppColors.success)),
          ]),
        );
      },
    );
  }

  Widget _modeSegment({
    required String label,
    required String? value,
    required int count,
    required IconData icon,
    required Color activeColor,
  }) {
    final isActive = _selectedMode == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedMode = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: isActive ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 14,
                color: isActive ? activeColor : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? activeColor : AppColors.textSecondary,
                )),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isActive
                    ? activeColor.withOpacity(0.13)
                    : AppColors.border.withOpacity(0.6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isActive ? activeColor : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, String value, {IconData? icon}) {
    final isSelected = _selectedStatus == value;
    return GestureDetector(
      onTap: () => _setStatus(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? AppColors.textPrimary : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 13,
                  color: isSelected ? Colors.white : AppColors.textSecondary),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: isSelected ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  

  Widget _buildVerificationList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _verificationStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Ошибка: ${snapshot.error}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }

        var docs = snapshot.data?.docs ?? [];

        
        if (_selectedMode != null) {
          if (_selectedMode == 'auto') {
            docs = docs.where((d) => d.data()['mode'] == 'auto').toList();
          } else {
            
            docs = docs.where((d) => d.data()['mode'] != 'auto').toList();
          }
        }

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.inbox_outlined,
                    size: 56, color: AppColors.textMuted),
                const SizedBox(height: 12),
                Text(
                  _emptyText(),
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            return _buildVerificationCard(docs[index]);
          },
        );
      },
    );
  }

  String _emptyText() {
    final modeLabel = _selectedMode == 'auto'
        ? ' (ИИ)'
        : _selectedMode == 'manual'
            ? ' (ручная)'
            : '';
    switch (_selectedStatus) {
      case 'pending':
        return 'Нет заявок на рассмотрении$modeLabel';
      case 'approved':
        return 'Пока никого не одобрили$modeLabel';
      case 'rejected':
        return 'Отклонённых заявок нет$modeLabel';
      default:
        return 'Заявок пока нет$modeLabel';
    }
  }

  Widget _buildVerificationCard(
      QueryDocumentSnapshot<Map<String, dynamic>> request) {
    final data = request.data();
    final userId = data['userId'] as String? ?? request.id;
    final status = data['status'] as String? ?? 'pending';
    final mode = data['mode'] as String?;
    final isAI = mode == 'auto';
    final submittedAt = (data['submittedAt'] as Timestamp?)?.toDate();
    final selfieUrl = data['selfieUrl'] as String?;
    final documentUrl = data['documentUrl'] as String?;
    final reviewNotes = data['reviewNotes'] as String?;
    final extractedName = (data['extractedName'] as String?)?.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            
            Row(
              children: [
                _StatusPill(status: status),
                const SizedBox(width: 8),
                _ModeBadge(isAI: isAI),
                const Spacer(),
                if (submittedAt != null)
                  Text(
                    _formatDate(submittedAt),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Удалить заявку',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  onPressed: () => _confirmDeleteRequest(userId),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _UserRow(userId: userId),
            if (extractedName != null && extractedName.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.badge_outlined,
                      size: 16, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Text('Имя из документа: ',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 13)),
                  Expanded(
                    child: Text(
                      extractedName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: 16),
            const Text(
              'Документы',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (selfieUrl != null) ...[
                  Expanded(
                    child: _buildDocumentPreview('Селфи', selfieUrl),
                  ),
                  const SizedBox(width: 10),
                ],
                if (documentUrl != null)
                  Expanded(
                    child: _buildDocumentPreview('Документ', documentUrl),
                  ),
              ],
            ),
            if (status == 'pending') ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showRejectDialog(userId),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Отклонить'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _approveVerification(userId),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Одобрить'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.textPrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (reviewNotes != null && reviewNotes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Комментарий',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reviewNotes,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentPreview(String label, String url) {
    return GestureDetector(
      onTap: () => _showFullImage(url),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 130,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
              image: DecorationImage(
                image: NetworkImage(url),
                fit: BoxFit.cover,
              ),
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.25),
                  ],
                  stops: const [0.6, 1.0],
                ),
              ),
              child: const Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.zoom_in_rounded,
                      color: Colors.white, size: 18),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFullImage(String url) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.9),
      builder: (_) => Stack(
        children: [
          Center(
            child: InteractiveViewer(
              child: Image.network(url, fit: BoxFit.contain),
            ),
          ),
          Positioned(
            top: 40,
            right: 16,
            child: IconButton(
              icon: const Icon(Icons.close_rounded,
                  color: Colors.white, size: 28),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _approveVerification(String userId) async {
    try {
      await _service.approve(userId);
      if (!mounted) return;
      _toast('Верификация одобрена', color: AppColors.success);
    } catch (e, st) {
      AppLogger.e(_tag, 'approve failed', error: e, stackTrace: st);
      if (mounted) _toast('Ошибка: $e', color: AppColors.error);
    }
  }

  Future<void> _confirmDeleteRequest(String userId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          'Удалить заявку?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: const Text(
          'Заявка и её история будут полностью удалены. '
          'Статус пользователя вернётся к «не подавал заявку».',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.resetToNotSubmitted(userId);
      if (!mounted) return;
      _toast('Заявка удалена', color: AppColors.success);
    } catch (e, st) {
      AppLogger.e(_tag, 'delete failed', error: e, stackTrace: st);
      if (mounted) _toast('Ошибка удаления: $e', color: AppColors.error);
    }
  }

  void _showRejectDialog(String userId) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          'Отклонить заявку',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Опишите, почему заявка не прошла — пользователь увидит это.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Например: документ нечёткий',
                hintStyle: const TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: AppColors.surface,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                      color: AppColors.textPrimary, width: 1.2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Отмена',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              _rejectVerification(userId, reasonController.text.trim());
            },
            child: const Text('Отклонить'),
          ),
        ],
      ),
    );
  }

  Future<void> _rejectVerification(String userId, String reason) async {
    try {
      await _service.reject(userId, reason: reason);
      if (!mounted) return;
      _toast('Заявка отклонена', color: AppColors.warning);
    } catch (e, st) {
      AppLogger.e(_tag, 'reject failed', error: e, stackTrace: st);
      if (mounted) _toast('Ошибка: $e', color: AppColors.error);
    }
  }

  void _toast(String msg, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color ?? AppColors.textPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'только что';
    if (diff.inHours < 1) return '${diff.inMinutes} мин назад';
    if (diff.inDays < 1) return '${diff.inHours} ч назад';
    if (diff.inDays < 7) return '${diff.inDays} д назад';
    return '${date.day}.${date.month.toString().padLeft(2, '0')}.${date.year}';
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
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
      case 'approved':
        color = AppColors.success;
        icon = Icons.check_circle_rounded;
        text = 'Одобрено';
        break;
      case 'rejected':
        color = AppColors.error;
        icon = Icons.cancel_rounded;
        text = 'Отклонено';
        break;
      default:
        color = AppColors.textMuted;
        icon = Icons.help_outline_rounded;
        text = 'Неизвестно';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.isAI});
  final bool isAI;

  @override
  Widget build(BuildContext context) {
    final color = isAI ? AppColors.success : const Color(0xFF8B5CF6);
    final icon = isAI ? Icons.smart_toy_rounded : Icons.person_rounded;
    final label = isAI ? 'ИИ' : 'Ручная';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, userSnapshot) {
        final userData = userSnapshot.data?.data();
        final name = userData?['name'] as String? ?? 'Неизвестно';
        final age = userData?['age'] ?? 0;
        final avatarUrl = userData?['avatarUrl'] as String?;

        return Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceAlt,
                border: Border.all(color: AppColors.border),
                image: avatarUrl != null && avatarUrl.isNotEmpty
                    ? DecorationImage(
                        image: NetworkImage(avatarUrl),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: avatarUrl == null || avatarUrl.isEmpty
                  ? const Icon(Icons.person_rounded,
                      color: AppColors.textMuted, size: 26)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$age лет · ID ${userId.length > 8 ? "${userId.substring(0, 8)}…" : userId}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
