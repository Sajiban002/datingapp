// Терминал-стиль панели мониторинга ML-проверки документов.
// Вкладка называется "Мониторинг", но внутри сохранён старый
// стиль терминала с разделами stream.log и approved.history.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class _Term {
  static const bg = Color(0xFF0D1117);
  static const bgAlt = Color(0xFF161B22);
  static const border = Color(0xFF21262D);
  static const text = Color(0xFFE6EDF3);
  static const muted = Color(0xFF8B949E);
  static const dim = Color(0xFF484F58);
  static const green = Color(0xFF3FB950);
  static const red = Color(0xFFF85149);
  static const amber = Color(0xFFE3B341);
  static const cyan = Color(0xFF39C5CF);
  static const mono = 'monospace';
}

class AdminMlMonitorPanel extends StatefulWidget {
  const AdminMlMonitorPanel({super.key});

  @override
  State<AdminMlMonitorPanel> createState() => _AdminMlMonitorPanelState();
}

class _AdminMlMonitorPanelState extends State<AdminMlMonitorPanel>
    with SingleTickerProviderStateMixin {
  final _db = FirebaseFirestore.instance;
  late final TabController _tab;
  bool _mlEnabled = true;
  bool _toggling = false;
  String _logFilter = 'all';

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _settingsStream;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _settingsStream =
        _db.collection('settings').doc('verification').snapshots();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _setMl(bool v) async {
    if (_toggling) return;
    setState(() => _toggling = true);
    try {
      await _db
          .collection('settings')
          .doc('verification')
          .set({'mlEnabled': v}, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Не удалось изменить настройку: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _Term.bg,
      child: Column(
        children: [
          _buildHeader(),
          _buildEngineBar(),
          _buildTabBar(),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [_buildLogsTab(), _buildHistoryTab()],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: _Term.bgAlt,
        border: Border(bottom: BorderSide(color: _Term.border)),
      ),
      child: Row(
        children: [
          _dot(_Term.red),
          const SizedBox(width: 6),
          _dot(_Term.amber),
          const SizedBox(width: 6),
          _dot(_Term.green),
          const SizedBox(width: 14),
          const Expanded(
            child: Text(
              'spark://admin/ml-verify  —  monitor',
              style: TextStyle(
                color: _Term.muted,
                fontFamily: _Term.mono,
                fontSize: 12,
              ),
            ),
          ),
          _liveDot(_mlEnabled),
          const SizedBox(width: 6),
          Text(
            _mlEnabled ? 'LIVE' : 'PAUSED',
            style: TextStyle(
              color: _mlEnabled ? _Term.green : _Term.dim,
              fontFamily: _Term.mono,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _dot(Color c) =>
      Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle));

  Widget _liveDot(bool on) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: on ? _Term.green : _Term.dim,
        shape: BoxShape.circle,
        boxShadow: on
            ? [BoxShadow(color: _Term.green.withOpacity(0.5), blurRadius: 6)]
            : null,
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  Widget _buildEngineBar() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _settingsStream,
      builder: (context, snap) {
        _mlEnabled = snap.data?.data()?['mlEnabled'] as bool? ?? true;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: const BoxDecoration(
            color: _Term.bg,
            border: Border(bottom: BorderSide(color: _Term.border)),
          ),
          child: Row(
            children: [
              const Text(
                r'$  vision.engine = ',
                style: TextStyle(
                  color: _Term.cyan,
                  fontFamily: _Term.mono,
                  fontSize: 13,
                ),
              ),
              Text(
                _mlEnabled ? 'ON' : 'OFF',
                style: TextStyle(
                  color: _mlEnabled ? _Term.green : _Term.red,
                  fontFamily: _Term.mono,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              _toggling
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _Term.green),
                    )
                  : Switch(
                      value: _mlEnabled,
                      activeColor: _Term.green,
                      inactiveTrackColor: _Term.border,
                      onChanged: _setMl,
                    ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      decoration: const BoxDecoration(
        color: _Term.bg,
        border: Border(bottom: BorderSide(color: _Term.border)),
      ),
      child: TabBar(
        controller: _tab,
        indicatorColor: _Term.green,
        labelColor: _Term.green,
        unselectedLabelColor: _Term.muted,
        labelStyle: const TextStyle(
            fontFamily: _Term.mono, fontSize: 13, fontWeight: FontWeight.bold),
        unselectedLabelStyle:
            const TextStyle(fontFamily: _Term.mono, fontSize: 13),
        tabs: const [
          Tab(
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Icon(Icons.terminal_rounded, size: 14),
                SizedBox(width: 6),
                Text('stream.log'),
              ])),
          Tab(
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Icon(Icons.history_rounded, size: 14),
                SizedBox(width: 6),
                Text('approved.history'),
              ])),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  Widget _buildLogsTab() {
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _db
                .collection('verification_requests')
                .orderBy('submittedAt', descending: true)
                .limit(80)
                .snapshots(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const _LoadingTerm();
              }
              if (snap.hasError) {
                return _EmptyTerm(text: 'ERR: ${snap.error}');
              }
              final docs = snap.data?.docs ?? [];
              final filtered = docs.where((d) {
                if (_logFilter == 'all') return true;
                final s = d.data()['status'] as String? ?? '';
                if (_logFilter == 'pending') {
                  return s == 'pending' || s == 'autoPending';
                }
                return s == _logFilter;
              }).toList();

              if (filtered.isEmpty) {
                return const _EmptyTerm(text: '// no entries match filter');
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                itemCount: filtered.length,
                itemBuilder: (_, i) => _LogEntry(doc: filtered[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: _Term.bg,
        border: Border(bottom: BorderSide(color: _Term.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Text('filter:',
                style: TextStyle(
                    color: _Term.muted, fontFamily: _Term.mono, fontSize: 12)),
            const SizedBox(width: 8),
            _chip('--all', 'all'),
            _chip('--approved', 'approved'),
            _chip('--rejected', 'rejected'),
            _chip('--pending', 'pending'),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, String value) {
    final active = _logFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: () => setState(() => _logFilter = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active ? _Term.amber.withOpacity(0.18) : _Term.bgAlt,
            border: Border.all(color: active ? _Term.amber : _Term.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? _Term.amber : _Term.muted,
              fontFamily: _Term.mono,
              fontSize: 11,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  Widget _buildHistoryTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db
          .collection('verification_requests')
          .where('status', whereIn: ['approved', 'rejected'])
          .orderBy('reviewedAt', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const _LoadingTerm();
        }
        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const _EmptyTerm(text: '// no approvals or rejections yet');
        }
        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          itemCount: docs.length,
          itemBuilder: (_, i) => _HistoryEntry(doc: docs[i]),
        );
      },
    );
  }
}

// ──────────────────────────────────────────────────────────────────
class _LogEntry extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  const _LogEntry({required this.doc});

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final ts = (data['submittedAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    final status = data['status'] as String? ?? 'pending';
    final autoCheck = data['autoCheck'] as Map<String, dynamic>?;
    final passed = data['autoCheckPassed'] == true;
    final mode = data['mode'] as String? ?? 'manual';

    final (tag, color) = switch (status) {
      'approved' => ('PASS', _Term.green),
      'rejected' => ('FAIL', _Term.red),
      'autoPending' => ('PEND', _Term.amber),
      _ => ('WAIT', _Term.muted),
    };

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _Term.bgAlt,
        border: Border.all(color: _Term.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(DateFormat('HH:mm:ss').format(ts),
                  style: const TextStyle(
                      color: _Term.muted,
                      fontFamily: _Term.mono,
                      fontSize: 11)),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  border: Border.all(color: color),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(tag,
                    style: TextStyle(
                        color: color,
                        fontFamily: _Term.mono,
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('user=${doc.id.substring(0, 10)}…  mode=$mode',
                    style: const TextStyle(
                        color: _Term.text,
                        fontFamily: _Term.mono,
                        fontSize: 11)),
              ),
            ],
          ),
          if (autoCheck != null) ...[
            const SizedBox(height: 6),
            _kv('doc_name', (autoCheck['extractedName'] as String?) ?? '—',
                color: ((autoCheck['extractedName'] as String?) ?? '').isNotEmpty
                    ? _Term.green
                    : _Term.red),
            _kv('face_match',
                '${(((autoCheck['faceSimilarity'] as num?)?.toDouble() ?? 0) * 100).toStringAsFixed(0)}%',
                color: _Term.cyan),
            _kv('selfie_faces', autoCheck['selfieFaces']?.toString() ?? '?',
                color: (autoCheck['selfieFaces'] == 1) ? _Term.green : _Term.red),
            _kv('doc_faces', autoCheck['documentFaces']?.toString() ?? '?',
                color: ((autoCheck['documentFaces'] as num?) ?? 0) >= 1
                    ? _Term.green
                    : _Term.red),
            _kv('result', passed ? 'PASSED' : 'FAILED',
                color: passed ? _Term.green : _Term.red),
          ],
        ],
      ),
    );
  }

  static Widget _kv(String k, String v, {Color color = _Term.text}) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Text('  $k = ',
              style: const TextStyle(
                  color: _Term.muted, fontFamily: _Term.mono, fontSize: 11)),
          Expanded(
            child: Text(v,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontFamily: _Term.mono, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────
class _HistoryEntry extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  const _HistoryEntry({required this.doc});

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final status = data['status'] as String? ?? 'pending';
    final reviewedAt = (data['reviewedAt'] as Timestamp?)?.toDate();
    final approved = status == 'approved';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _Term.bgAlt,
        border: Border.all(color: approved ? _Term.green : _Term.red, width: 0.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(approved ? Icons.check_circle : Icons.cancel,
              color: approved ? _Term.green : _Term.red, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${reviewedAt != null ? DateFormat('dd.MM HH:mm').format(reviewedAt) : '?'}  user=${doc.id.substring(0, 10)}…',
              style: const TextStyle(
                  color: _Term.text,
                  fontFamily: _Term.mono,
                  fontSize: 11),
            ),
          ),
          Text(approved ? 'APPROVED' : 'REJECTED',
              style: TextStyle(
                  color: approved ? _Term.green : _Term.red,
                  fontFamily: _Term.mono,
                  fontSize: 11,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _LoadingTerm extends StatelessWidget {
  const _LoadingTerm();
  @override
  Widget build(BuildContext context) => const Center(
        child: Text('// loading stream...',
            style: TextStyle(color: _Term.muted, fontFamily: _Term.mono)),
      );
}

class _EmptyTerm extends StatelessWidget {
  final String text;
  const _EmptyTerm({required this.text});
  @override
  Widget build(BuildContext context) => Center(
        child: Text(text,
            style:
                const TextStyle(color: _Term.dim, fontFamily: _Term.mono)),
      );
}
