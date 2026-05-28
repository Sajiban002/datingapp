// Простая панель мониторинга системы.
// Заменяет старую вкладку «ML Мониторинг».
// Показывает базовую статистику приложения + переключатель авто-проверки (ML).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AdminMonitorPanel extends StatefulWidget {
  const AdminMonitorPanel({super.key});

  @override
  State<AdminMonitorPanel> createState() => _AdminMonitorPanelState();
}

class _AdminMonitorPanelState extends State<AdminMonitorPanel> {
  final _db = FirebaseFirestore.instance;
  bool _loading = true;
  bool _togglingMl = false;

  int _usersTotal = 0;
  int _usersOnline = 0;
  int _usersVerified = 0;
  int _verificationPending = 0;
  int _verificationApproved = 0;
  int _verificationRejected = 0;
  int _reportsOpen = 0;
  int _chatsTotal = 0;
  int _roomsTotal = 0;

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _settingsStream =
      _db.collection('settings').doc('verification').snapshots();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    try {
      final users = await _db.collection('users').get();
      _usersTotal = users.size;
      _usersOnline =
          users.docs.where((d) => d.data()['isOnline'] == true).length;
      _usersVerified =
          users.docs.where((d) => d.data()['isVerified'] == true).length;

      final reqs = await _db.collection('verification_requests').get();
      _verificationPending = reqs.docs.where((d) {
        final s = d.data()['status'];
        return s == 'pending' || s == 'autoPending';
      }).length;
      _verificationApproved =
          reqs.docs.where((d) => d.data()['status'] == 'approved').length;
      _verificationRejected =
          reqs.docs.where((d) => d.data()['status'] == 'rejected').length;

      final reports = await _db
          .collection('user_reports')
          .where('status', isEqualTo: 'open')
          .get();
      _reportsOpen = reports.size;

      final chats = await _db.collection('chats').get();
      _chatsTotal = chats.size;

      final rooms = await _db.collection('rooms').get();
      _roomsTotal = rooms.size;
    } catch (_) {
      // молча — для прод-режима не показываем стек ошибки
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setMl(bool value) async {
    if (_togglingMl) return;
    setState(() => _togglingMl = true);
    try {
      await _db
          .collection('settings')
          .doc('verification')
          .set({'mlEnabled': value}, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              value
                  ? 'Авто-проверка включена'
                  : 'Авто-проверка выключена. Новые заявки пойдут в ручную модерацию.',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingMl = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.brand,
        child: _loading
            ? const _LoadingState()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  _SectionTitle('Авто-проверка документов'),
                  _MlToggleCard(
                    stream: _settingsStream,
                    busy: _togglingMl,
                    onChanged: _setMl,
                  ),
                  const SizedBox(height: 24),
                  _SectionTitle('Пользователи'),
                  _MetricGrid([
                    _Metric('Всего', _usersTotal.toString(),
                        Icons.people_alt_rounded, AppColors.brand),
                    _Metric('Онлайн', _usersOnline.toString(), Icons.circle,
                        Colors.green),
                    _Metric('Верифицированы', _usersVerified.toString(),
                        Icons.verified_rounded, Colors.blue),
                  ]),
                  const SizedBox(height: 24),
                  _SectionTitle('Верификация'),
                  _MetricGrid([
                    _Metric(
                        'В очереди',
                        _verificationPending.toString(),
                        Icons.hourglass_top_rounded,
                        Colors.amber.shade700),
                    _Metric('Одобрено', _verificationApproved.toString(),
                        Icons.check_circle_rounded, Colors.green),
                    _Metric('Отклонено', _verificationRejected.toString(),
                        Icons.cancel_rounded, Colors.red),
                  ]),
                  const SizedBox(height: 24),
                  _SectionTitle('Контент'),
                  _MetricGrid([
                    _Metric('Чаты', _chatsTotal.toString(),
                        Icons.chat_bubble_outline_rounded, AppColors.brand),
                    _Metric('Комнаты', _roomsTotal.toString(),
                        Icons.forum_rounded, Colors.deepPurple),
                    _Metric('Жалобы', _reportsOpen.toString(),
                        Icons.report_problem_rounded, Colors.orange),
                  ]),
                  const SizedBox(height: 24),
                  Center(
                    child: TextButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Обновить'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        textStyle: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MlToggleCard extends StatelessWidget {
  final Stream<DocumentSnapshot<Map<String, dynamic>>> stream;
  final bool busy;
  final ValueChanged<bool> onChanged;

  const _MlToggleCard({
    required this.stream,
    required this.busy,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        final mlEnabled = snap.data?.data()?['mlEnabled'] as bool? ?? true;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (mlEnabled ? Colors.green : Colors.grey)
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  mlEnabled
                      ? Icons.auto_awesome_rounded
                      : Icons.do_not_disturb_on_rounded,
                  color: mlEnabled ? Colors.green : Colors.grey,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ML авто-проверка',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mlEnabled
                          ? 'Включена. Заявки проходят авто-распознавание.'
                          : 'Выключена. Все заявки идут в ручную модерацию.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: AppColors.brand),
                    )
                  : Switch.adaptive(
                      value: mlEnabled,
                      activeColor: AppColors.brand,
                      onChanged: onChanged,
                    ),
            ],
          ),
        );
      },
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(
          strokeWidth: 2.2, color: AppColors.brand),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  final List<_Metric> items;
  const _MetricGrid(this.items);

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.95,
      children: items.map((m) => _MetricCard(m)).toList(),
    );
  }
}

class _Metric {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _Metric(this.label, this.value, this.icon, this.color);
}

class _MetricCard extends StatelessWidget {
  final _Metric m;
  const _MetricCard(this.m);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: m.color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(m.icon, color: m.color, size: 18),
          ),
          const SizedBox(height: 10),
          Text(
            m.value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            m.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
