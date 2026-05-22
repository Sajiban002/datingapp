// ─────────────────────────────────────────────────────────────────────────────
//  Admin ML Monitor Panel — terminal-style UI
//  ─ Whole panel rendered as a dark terminal (monospace, traffic-lights, prompt)
//  ─ Live log stream: one collapsible "block" per ML request
//  ─ History tab: tail-log of approved users with status/filter chips
//  ─ Click any user_id line to expand and inspect photos + structured log
// ─────────────────────────────────────────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

// ── Terminal palette (VS Code Dark+) ────────────────────────────────────────
class _Term {
  static const bg = Color(0xFF0D1117);
  static const bgAlt = Color(0xFF161B22);
  static const border = Color(0xFF21262D);
  static const borderDim = Color(0xFF1B2027);
  static const text = Color(0xFFE6EDF3);
  static const muted = Color(0xFF8B949E);
  static const dim = Color(0xFF484F58);
  static const green = Color(0xFF3FB950);
  static const red = Color(0xFFF85149);
  static const amber = Color(0xFFE3B341);
  static const blue = Color(0xFF58A6FF);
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
  bool _mlEnabled = true;
  bool _togglingMl = false;
  String? _expandedId;
  late final TabController _tab;

  /// 'all' | 'pass' | 'fail' | 'pending'
  String _logFilter = 'all';

  /// 'all' | 'today' | 'week'
  String _historyFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Term.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTerminalHeader(),
          _buildToggleBar(),
          _buildTabBar(),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [_buildLogsTab(), _buildApprovedTab()],
            ),
          ),
        ],
      ),
    );
  }

  // ── Terminal window chrome ────────────────────────────────────────────────
  Widget _buildTerminalHeader() {
    return Container(
      color: _Term.bgAlt,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        _trafficDot(const Color(0xFFFF5F57)),
        const SizedBox(width: 6),
        _trafficDot(const Color(0xFFFFBD2E)),
        const SizedBox(width: 6),
        _trafficDot(const Color(0xFF28CA41)),
        const SizedBox(width: 14),
        const Expanded(
          child: Text(
            'spark://admin/ml-verify  —  monitor',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _Term.mono,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _Term.muted,
              letterSpacing: 0.2,
            ),
          ),
        ),
        Row(children: [
          _liveDot(_mlEnabled),
          const SizedBox(width: 5),
          Text(
            _mlEnabled ? 'LIVE' : 'PAUSED',
            style: TextStyle(
              fontFamily: _Term.mono,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _mlEnabled ? _Term.green : _Term.dim,
              letterSpacing: 0.5,
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _trafficDot(Color c) => Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );

  Widget _liveDot(bool active) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: active ? _Term.green : _Term.dim,
          shape: BoxShape.circle,
          boxShadow: active
              ? [
                  BoxShadow(
                      color: _Term.green.withOpacity(0.7),
                      blurRadius: 6,
                      spreadRadius: 1)
                ]
              : null,
        ),
      );

  // ── ML toggle bar (terminal-style boolean) ────────────────────────────────
  Widget _buildToggleBar() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _db.collection('settings').doc('verification').snapshots(),
      builder: (context, snap) {
        _mlEnabled = snap.data?.data()?['mlEnabled'] as bool? ?? true;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: _Term.bg,
            border: Border(
                top: BorderSide(color: _Term.border),
                bottom: BorderSide(color: _Term.border)),
          ),
          child: Row(children: [
            const Text('\$ ',
                style: TextStyle(
                    fontFamily: _Term.mono,
                    fontSize: 12,
                    color: _Term.green,
                    fontWeight: FontWeight.w700)),
            const Text('mlkit.engine = ',
                style: TextStyle(
                    fontFamily: _Term.mono,
                    fontSize: 12,
                    color: _Term.text)),
            Text(_mlEnabled ? 'ON' : 'OFF',
                style: TextStyle(
                    fontFamily: _Term.mono,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _mlEnabled ? _Term.green : _Term.red)),
            const Spacer(),
            _togglingMl
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: _Term.green))
                : Transform.scale(
                    scale: 0.85,
                    child: Switch(
                      value: _mlEnabled,
                      activeColor: _Term.green,
                      activeTrackColor: _Term.green.withOpacity(0.35),
                      inactiveThumbColor: _Term.dim,
                      inactiveTrackColor: _Term.border,
                      onChanged: _toggleMl,
                    ),
                  ),
          ]),
        );
      },
    );
  }

  Future<void> _toggleMl(bool value) async {
    setState(() => _togglingMl = true);
    try {
      await _db
          .collection('settings')
          .doc('verification')
          .set({'mlEnabled': value}, SetOptions(merge: true));
    } catch (e) {
      if (mounted) _showToast('ERROR: $e', error: true);
    } finally {
      if (mounted) setState(() => _togglingMl = false);
    }
  }

  // ── Tab strip styled as terminal tabs ─────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      color: _Term.bgAlt,
      child: TabBar(
        controller: _tab,
        labelColor: _Term.green,
        unselectedLabelColor: _Term.muted,
        indicatorColor: _Term.green,
        indicatorWeight: 2,
        labelStyle: const TextStyle(
            fontFamily: _Term.mono,
            fontSize: 12.5,
            fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
            fontFamily: _Term.mono,
            fontSize: 12.5,
            fontWeight: FontWeight.w500),
        tabs: const [
          Tab(
            height: 38,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.terminal_rounded, size: 14),
              SizedBox(width: 6),
              Text('stream.log'),
            ]),
          ),
          Tab(
            height: 38,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.history_rounded, size: 14),
              SizedBox(width: 6),
              Text('approved.history'),
            ]),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  TAB 1 — Live log stream
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildLogsTab() {
    return Column(
        children: [_buildLogFilterRow(), Expanded(child: _buildLogStream())]);
  }

  Widget _buildLogFilterRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: _Term.bg,
        border: Border(bottom: BorderSide(color: _Term.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          const Text('filter: ',
              style: TextStyle(
                  fontFamily: _Term.mono,
                  fontSize: 11.5,
                  color: _Term.muted)),
          _logChip('all', 'all', _Term.blue),
          const SizedBox(width: 6),
          _logChip('approved', 'pass', _Term.green),
          const SizedBox(width: 6),
          _logChip('rejected', 'fail', _Term.red),
          const SizedBox(width: 6),
          _logChip('pending', 'pending', _Term.amber),
        ]),
      ),
    );
  }

  Widget _logChip(String label, String value, Color color) {
    final active = _logFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _logFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? color.withOpacity(0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? color : _Term.border),
        ),
        child: Text('--$label',
            style: TextStyle(
              fontFamily: _Term.mono,
              fontSize: 11,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? color : _Term.muted,
            )),
      ),
    );
  }

  Widget _buildLogStream() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db
          .collection('verification_requests')
          .where('mode', isEqualTo: 'auto')
          .orderBy('submittedAt', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return _loadingPlaceholder();
        }
        if (snap.hasError) {
          return _errorPlaceholder(snap.error.toString());
        }
        var docs = snap.data?.docs ?? [];

        if (_logFilter != 'all') {
          docs = docs.where((d) {
            final status = d.data()['status'] as String?;
            switch (_logFilter) {
              case 'pass':
                return status == 'approved';
              case 'fail':
                return status == 'rejected';
              case 'pending':
                return status == 'autoPending';
              default:
                return true;
            }
          }).toList();
        }

        if (docs.isEmpty) {
          return _emptyPlaceholder(
              icon: Icons.search_off_rounded,
              title: '// no records',
              subtitle: 'awaiting mlkit verification events...');
        }

        return Container(
          color: _Term.bg,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 80),
            itemCount: docs.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) return _promptLine(docs.length);
              return _buildLogBlock(docs[i - 1]);
            },
          ),
        );
      },
    );
  }

  Widget _promptLine(int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        const Text('▶ ',
            style: TextStyle(
                fontFamily: _Term.mono,
                fontSize: 12,
                color: _Term.green,
                fontWeight: FontWeight.w800)),
        const Text('tail -f mlkit.stream',
            style: TextStyle(
                fontFamily: _Term.mono,
                fontSize: 12,
                color: _Term.text)),
        const SizedBox(width: 8),
        Text('# $count entries',
            style: const TextStyle(
                fontFamily: _Term.mono, fontSize: 11, color: _Term.dim)),
      ]),
    );
  }

  Widget _buildLogBlock(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final userId = data['userId'] as String? ?? doc.id;
    final status = data['status'] as String? ?? 'unknown';
    final passed = data['autoCheckPassed'] as bool? ?? false;
    final autoCheck = data['autoCheck'] as Map<String, dynamic>?;
    final submittedAt = (data['submittedAt'] as Timestamp?)?.toDate();
    final selfieUrl = data['selfieUrl'] as String?;
    final documentUrl = data['documentUrl'] as String?;
    final isExpanded = _expandedId == doc.id;

    final nameSim = autoCheck?['nameSimilarity'] as double? ?? 0.0;
    final matchedName = autoCheck?['matchedName'] as bool? ?? false;
    final faceCount = autoCheck?['faceCount'] as int? ?? 0;

    final time = submittedAt != null
        ? DateFormat('HH:mm:ss').format(submittedAt)
        : '--:--:--';
    final date = submittedAt != null
        ? DateFormat('yyyy-MM-dd').format(submittedAt)
        : '----';

    final shortId =
        userId.length > 10 ? userId.substring(0, 10) : userId;

    final levelColor = _statusColor(status);
    final levelLabel = _statusLabel(status).toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isExpanded ? _Term.bgAlt : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border:
            Border.all(color: isExpanded ? _Term.border : _Term.borderDim),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Single-line summary (clickable)
          InkWell(
            onTap: () =>
                setState(() => _expandedId = isExpanded ? null : doc.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('[$time]',
                      style: const TextStyle(
                          fontFamily: _Term.mono,
                          fontSize: 11,
                          color: _Term.dim)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: levelColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      levelLabel.padRight(8),
                      style: TextStyle(
                          fontFamily: _Term.mono,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: levelColor,
                          letterSpacing: 0.4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichText(
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: const TextStyle(
                            fontFamily: _Term.mono,
                            fontSize: 11.5,
                            color: _Term.text,
                            height: 1.3),
                        children: [
                          TextSpan(
                              text: 'user=',
                              style: TextStyle(
                                  color: _Term.muted.withOpacity(0.85))),
                          TextSpan(text: '$shortId  '),
                          TextSpan(
                              text: 'name_match=',
                              style: TextStyle(
                                  color: _Term.muted.withOpacity(0.85))),
                          TextSpan(
                              text: matchedName ? 'true' : 'false',
                              style: TextStyle(
                                  color: matchedName
                                      ? _Term.green
                                      : _Term.red)),
                          const TextSpan(text: '  '),
                          TextSpan(
                              text: 'face=',
                              style: TextStyle(
                                  color: _Term.muted.withOpacity(0.85))),
                          TextSpan(
                              text: '$faceCount',
                              style: TextStyle(
                                  color: faceCount == 1
                                      ? _Term.green
                                      : _Term.red)),
                          const TextSpan(text: '  '),
                          TextSpan(
                              text: 'sim=',
                              style: TextStyle(
                                  color: _Term.muted.withOpacity(0.85))),
                          TextSpan(
                              text: '${(nameSim * 100).round()}%',
                              style: TextStyle(
                                  color: nameSim >= 0.5
                                      ? _Term.green
                                      : _Term.amber)),
                          const TextSpan(text: '  '),
                          TextSpan(
                              text: passed ? '✓' : '✗',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: passed
                                      ? _Term.green
                                      : _Term.red)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _Term.muted,
                      size: 16),
                ],
              ),
            ),
          ),

          if (isExpanded)
            _buildExpandedBody(
              userId: userId,
              date: date,
              time: time,
              autoCheck: autoCheck,
              passed: passed,
              selfieUrl: selfieUrl,
              documentUrl: documentUrl,
            ),
        ],
      ),
    );
  }

  Widget _buildExpandedBody({
    required String userId,
    required String date,
    required String time,
    required Map<String, dynamic>? autoCheck,
    required bool passed,
    required String? selfieUrl,
    required String? documentUrl,
  }) {
    final nameSim = autoCheck?['nameSimilarity'] as double? ?? 0.0;
    final matchedName = autoCheck?['matchedName'] as bool? ?? false;
    final recognizedText = autoCheck?['recognizedText'] as String? ?? '';
    final faceCount = autoCheck?['faceCount'] as int? ?? 0;

    final logs = <_LogEntry>[
      _LogEntry(time, 'INFO',
          '[$date] session_start  engine=MLKit  mode=auto'),
      _LogEntry(time, 'INFO', 'user_id=$userId'),
      _LogEntry(time, 'INFO', 'pipeline=TextRecognizer + FaceDetector'),
      _LogEntry(time, 'INFO',
          'ocr_text_length=${recognizedText.length} chars'),
      if (recognizedText.isNotEmpty)
        _LogEntry(
            time,
            'TEXT',
            recognizedText.length > 220
                ? '${recognizedText.substring(0, 220)}...'
                : recognizedText),
      _LogEntry(
        time,
        matchedName ? 'PASS' : 'FAIL',
        'name_match=${matchedName ? "true" : "false"}  '
        'similarity=${(nameSim * 100).round()}%',
      ),
      _LogEntry(
        time,
        faceCount == 1 ? 'PASS' : 'FAIL',
        'face_detection  faces_found=$faceCount  expected=1  '
        'result=${faceCount == 1 ? "OK" : "FAILED"}',
      ),
      _LogEntry(
        time,
        passed ? 'PASS' : 'FAIL',
        passed
            ? 'FINAL_RESULT=APPROVED  ✓ all checks passed'
            : 'FINAL_RESULT=REJECTED  ✗ one or more checks failed',
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _Term.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (selfieUrl != null || documentUrl != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: _Term.bg,
                border: Border(bottom: BorderSide(color: _Term.borderDim)),
              ),
              child: Row(children: [
                if (selfieUrl != null)
                  Expanded(child: _photoThumb(selfieUrl, '// selfie.jpg')),
                if (selfieUrl != null && documentUrl != null)
                  const SizedBox(width: 10),
                if (documentUrl != null)
                  Expanded(
                      child: _photoThumb(documentUrl, '// document.jpg')),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: Row(children: [
              const Text('── log output ──',
                  style: TextStyle(
                      fontFamily: _Term.mono,
                      fontSize: 10.5,
                      color: _Term.muted)),
              const Spacer(),
              InkWell(
                onTap: () => _copyLogs(logs),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding:
                      EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(children: [
                    Icon(Icons.copy_rounded, size: 11, color: _Term.muted),
                    SizedBox(width: 4),
                    Text('copy',
                        style: TextStyle(
                            fontFamily: _Term.mono,
                            fontSize: 10.5,
                            color: _Term.muted)),
                  ]),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: logs.map(_buildLogLine).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogLine(_LogEntry e) {
    Color levelColor;
    switch (e.level) {
      case 'PASS':
        levelColor = _Term.green;
        break;
      case 'FAIL':
        levelColor = _Term.red;
        break;
      case 'TEXT':
        levelColor = _Term.amber;
        break;
      default:
        levelColor = _Term.cyan;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.time,
              style: const TextStyle(
                  fontFamily: _Term.mono,
                  fontSize: 10.5,
                  color: _Term.dim)),
          const SizedBox(width: 8),
          SizedBox(
            width: 38,
            child: Text(e.level,
                style: TextStyle(
                    fontFamily: _Term.mono,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: levelColor)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(e.msg,
                style: const TextStyle(
                    fontFamily: _Term.mono,
                    fontSize: 10.5,
                    color: _Term.text,
                    height: 1.45)),
          ),
        ],
      ),
    );
  }

  Widget _photoThumb(String url, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontFamily: _Term.mono,
                fontSize: 10.5,
                color: _Term.muted)),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.network(
            url,
            height: 110,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              height: 110,
              color: _Term.bgAlt,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined,
                  color: _Term.dim, size: 22),
            ),
          ),
        ),
      ],
    );
  }

  void _copyLogs(List<_LogEntry> logs) {
    final text = logs
        .map((e) => '[${e.time}] ${e.level.padRight(4)} ${e.msg}')
        .join('\n');
    Clipboard.setData(ClipboardData(text: text));
    _showToast('// logs copied to clipboard');
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  TAB 2 — Approved history
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildApprovedTab() {
    return Column(children: [
      _buildHistoryFilterRow(),
      Expanded(child: _buildHistoryStream()),
    ]);
  }

  Widget _buildHistoryFilterRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: _Term.bg,
        border: Border(bottom: BorderSide(color: _Term.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          const Text('--since: ',
              style: TextStyle(
                  fontFamily: _Term.mono,
                  fontSize: 11.5,
                  color: _Term.muted)),
          _historyChip('all-time', 'all'),
          const SizedBox(width: 6),
          _historyChip('today', 'today'),
          const SizedBox(width: 6),
          _historyChip('week', 'week'),
        ]),
      ),
    );
  }

  Widget _historyChip(String label, String value) {
    final active = _historyFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _historyFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? _Term.green.withOpacity(0.13) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? _Term.green : _Term.border),
        ),
        child: Text(label,
            style: TextStyle(
              fontFamily: _Term.mono,
              fontSize: 11,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? _Term.green : _Term.muted,
            )),
      ),
    );
  }

  Widget _buildHistoryStream() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db
          .collection('verification_requests')
          .where('mode', isEqualTo: 'auto')
          .where('status', isEqualTo: 'approved')
          .orderBy('submittedAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return _loadingPlaceholder();
        }
        if (snap.hasError) {
          return _errorPlaceholder(snap.error.toString());
        }
        var docs = snap.data?.docs ?? [];

        if (_historyFilter != 'all') {
          final now = DateTime.now();
          final since = _historyFilter == 'today'
              ? DateTime(now.year, now.month, now.day)
              : now.subtract(const Duration(days: 7));
          docs = docs.where((d) {
            final t = (d.data()['submittedAt'] as Timestamp?)?.toDate();
            return t != null && t.isAfter(since);
          }).toList();
        }

        if (docs.isEmpty) {
          return _emptyPlaceholder(
              icon: Icons.history_toggle_off_rounded,
              title: '// no approvals yet',
              subtitle: 'history will populate as ML approves users');
        }

        return Container(
          color: _Term.bg,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 80),
            itemCount: docs.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    const Text('▶ ',
                        style: TextStyle(
                            fontFamily: _Term.mono,
                            fontSize: 12,
                            color: _Term.green,
                            fontWeight: FontWeight.w800)),
                    const Text('cat mlkit.approved.log',
                        style: TextStyle(
                            fontFamily: _Term.mono,
                            fontSize: 12,
                            color: _Term.text)),
                    const SizedBox(width: 8),
                    Text('# ${docs.length} approved',
                        style: const TextStyle(
                            fontFamily: _Term.mono,
                            fontSize: 11,
                            color: _Term.dim)),
                  ]),
                );
              }
              return _buildHistoryCard(docs[i - 1]);
            },
          ),
        );
      },
    );
  }

  Widget _buildHistoryCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final userId = data['userId'] as String? ?? doc.id;
    final submittedAt = (data['submittedAt'] as Timestamp?)?.toDate();
    final auto = data['autoCheck'] as Map<String, dynamic>?;
    final nameSim = auto?['nameSimilarity'] as double? ?? 0.0;
    final matchedName = auto?['matchedName'] as bool? ?? false;
    final faceCount = auto?['faceCount'] as int? ?? 0;
    final selfieUrl = data['selfieUrl'] as String?;

    final t = submittedAt != null
        ? DateFormat('HH:mm:ss').format(submittedAt)
        : '--:--:--';
    final d = submittedAt != null
        ? DateFormat('yyyy-MM-dd').format(submittedAt)
        : '----';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _Term.bgAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: _Term.green.withOpacity(0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        _HistoryAvatar(url: selfieUrl),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _UserNameLine(userId: userId),
              const SizedBox(height: 4),
              RichText(
                text: TextSpan(
                  style: const TextStyle(
                      fontFamily: _Term.mono,
                      fontSize: 10.5,
                      color: _Term.muted),
                  children: [
                    TextSpan(
                        text: '[$d $t]  ',
                        style: const TextStyle(color: _Term.dim)),
                    const TextSpan(text: 'name='),
                    TextSpan(
                        text: matchedName ? 'OK' : 'FAIL',
                        style: TextStyle(
                            color: matchedName ? _Term.green : _Term.red,
                            fontWeight: FontWeight.w700)),
                    const TextSpan(text: '  face='),
                    TextSpan(
                        text: '$faceCount',
                        style: TextStyle(
                            color: faceCount == 1 ? _Term.green : _Term.red,
                            fontWeight: FontWeight.w700)),
                    const TextSpan(text: '  sim='),
                    TextSpan(
                        text: '${(nameSim * 100).round()}%',
                        style: TextStyle(
                            color: nameSim >= 0.5 ? _Term.green : _Term.amber,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: _Term.green.withOpacity(0.12),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _Term.green.withOpacity(0.45)),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.smart_toy_rounded, size: 10, color: _Term.green),
            SizedBox(width: 4),
            Text('AI',
                style: TextStyle(
                  fontFamily: _Term.mono,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: _Term.green,
                  letterSpacing: 0.5,
                )),
          ]),
        ),
      ]),
    );
  }

  // ── Placeholders ──────────────────────────────────────────────────────────
  Widget _loadingPlaceholder() => Container(
        color: _Term.bg,
        child: const Center(
            child: CircularProgressIndicator(color: _Term.green)),
      );

  Widget _errorPlaceholder(String err) => Container(
        color: _Term.bg,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Text('ERROR: $err',
            style: const TextStyle(
                fontFamily: _Term.mono, color: _Term.red, fontSize: 12)),
      );

  Widget _emptyPlaceholder({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      color: _Term.bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 42, color: _Term.dim),
        const SizedBox(height: 12),
        Text(title,
            style: const TextStyle(
                fontFamily: _Term.mono,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _Term.muted)),
        const SizedBox(height: 4),
        Text(subtitle,
            style: const TextStyle(
                fontFamily: _Term.mono, fontSize: 11, color: _Term.dim)),
      ]),
    );
  }

  void _showToast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg,
            style: TextStyle(
                fontFamily: _Term.mono,
                color: error ? _Term.red : _Term.green,
                fontSize: 12)),
        backgroundColor: _Term.bgAlt,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
              color: error
                  ? _Term.red.withOpacity(0.4)
                  : _Term.green.withOpacity(0.4)),
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return _Term.green;
      case 'rejected':
        return _Term.red;
      case 'autoPending':
        return _Term.amber;
      default:
        return _Term.muted;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'PASS';
      case 'rejected':
        return 'FAIL';
      case 'autoPending':
        return 'PEND';
      default:
        return status;
    }
  }
}

// ─── Sub-widgets ─────────────────────────────────────────────────────────────

class _HistoryAvatar extends StatelessWidget {
  const _HistoryAvatar({this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _Term.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _Term.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null && url!.isNotEmpty
          ? Image.network(url!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallback())
          : _fallback(),
    );
  }

  Widget _fallback() => Container(
        color: _Term.bg,
        alignment: Alignment.center,
        child:
            const Icon(Icons.person_rounded, color: _Term.dim, size: 22),
      );
}

class _UserNameLine extends StatelessWidget {
  const _UserNameLine({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future:
          FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final name = data?['name'] as String? ?? 'unknown';
        final age = data?['age'];
        return RichText(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            style: const TextStyle(
                fontFamily: _Term.mono,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _Term.text),
            children: [
              const TextSpan(
                  text: '> ', style: TextStyle(color: _Term.green)),
              TextSpan(text: name),
              if (age != null)
                TextSpan(
                    text: ', $age',
                    style: const TextStyle(
                        color: _Term.muted, fontWeight: FontWeight.w500)),
            ],
          ),
        );
      },
    );
  }
}

class _LogEntry {
  const _LogEntry(this.time, this.level, this.msg);
  final String time;
  final String level;
  final String msg;
}
