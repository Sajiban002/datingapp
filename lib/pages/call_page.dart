
import 'dart:async';

import 'package:dating_app/models/call_model.dart';
import 'package:dating_app/services/call_service.dart';
import 'package:flutter/material.dart';

class CallPage extends StatefulWidget {
  const CallPage({
    super.key,
    required this.callId,
    required this.callService,
    required this.incoming,
    required this.peerName,
    required this.peerAvatar,
  });

  final String callId;
  final CallService callService;
  final bool incoming;
  final String peerName;
  final String peerAvatar;

  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  late StreamSubscription<CallModel> _sub;

  CallStatus _status = CallStatus.ringing;
  DateTime? _activeSince;
  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  bool _muted = false;
  bool _speaker = false;
  bool _accepting = false;

  @override
  void initState() {
    super.initState();
    if (!widget.incoming) {
      _status = CallStatus.ringing;
    }
    _sub = widget.callService.watchCall(widget.callId).listen((model) {
      if (!mounted) return;
      setState(() {
        _status = model.status;
        if (model.isActive && _activeSince == null) {
          _activeSince = model.answeredAt ?? DateTime.now();
          _startTicker();
        }
      });
      if (model.isOver) {
        _popAfterShortDelay();
      }
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _activeSince == null) return;
      setState(() => _elapsed = DateTime.now().difference(_activeSince!));
    });
  }

  Future<void> _popAfterShortDelay() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() => _accepting = true);
    try {
      await widget.callService.acceptCall(widget.callId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось принять: $e')),
      );
      Navigator.of(context).maybePop();
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _decline() async {
    await widget.callService.declineCall(widget.callId);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _hangUp() async {
    await widget.callService.hangUp();
    if (mounted) Navigator.of(context).maybePop();
  }

  void _toggleMute() {
    final next = !_muted;
    widget.callService.setMuted(next);
    setState(() => _muted = next);
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speaker;
    await widget.callService.setSpeakerphone(next);
    setState(() => _speaker = next);
  }

  @override
  void dispose() {
    _sub.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final incomingRinging =
        widget.incoming && _status == CallStatus.ringing && _activeSince == null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            children: [
              const SizedBox(height: 20),
              Text(
                _headerLabel(),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 32),
              _Avatar(url: widget.peerAvatar, name: widget.peerName),
              const SizedBox(height: 20),
              Text(
                widget.peerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _subLabel(),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              if (incomingRinging)
                _IncomingControls(
                  onAccept: _accept,
                  onDecline: _decline,
                  accepting: _accepting,
                )
              else
                _InCallControls(
                  muted: _muted,
                  speaker: _speaker,
                  onMute: _toggleMute,
                  onSpeaker: _toggleSpeaker,
                  onHangUp: _hangUp,
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  String _headerLabel() {
    if (_status == CallStatus.active) return 'Звонок идёт';
    if (widget.incoming) return 'Входящий звонок';
    return 'Исходящий звонок';
  }

  String _subLabel() {
    switch (_status) {
      case CallStatus.ringing:
        return widget.incoming ? 'хочет поговорить' : 'вызов…';
      case CallStatus.active:
        return _fmt(_elapsed);
      case CallStatus.declined:
        return 'Отклонено';
      case CallStatus.missed:
        return 'Пропущено';
      case CallStatus.ended:
        return 'Завершён';
      case CallStatus.unknown:
        return '';
    }
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = two(d.inMinutes.remainder(60));
    final s = two(d.inSeconds.remainder(60));
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.name});
  final String url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final initials = name.isNotEmpty
        ? name.trim().split(RegExp(r'\s+')).take(2).map((e) => e[0]).join()
        : '?';
    return Container(
      width: 140,
      height: 140,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(0.08),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isEmpty
          ? Center(
              child: Text(
                initials.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 46,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Center(
                child: Text(
                  initials.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 46,
                  ),
                ),
              ),
            ),
    );
  }
}

class _IncomingControls extends StatelessWidget {
  const _IncomingControls({
    required this.onAccept,
    required this.onDecline,
    required this.accepting,
  });

  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final bool accepting;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _BigCircleButton(
          icon: Icons.call_end_rounded,
          background: Colors.red,
          label: 'Отклонить',
          onTap: onDecline,
        ),
        _BigCircleButton(
          icon: Icons.call_rounded,
          background: Colors.green,
          label: 'Принять',
          onTap: accepting ? null : onAccept,
        ),
      ],
    );
  }
}

class _InCallControls extends StatelessWidget {
  const _InCallControls({
    required this.muted,
    required this.speaker,
    required this.onMute,
    required this.onSpeaker,
    required this.onHangUp,
  });

  final bool muted;
  final bool speaker;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;
  final VoidCallback onHangUp;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _BigCircleButton(
          icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
          background: muted ? Colors.white : Colors.white.withOpacity(0.12),
          iconColor: muted ? Colors.black : Colors.white,
          label: muted ? 'Микро выкл.' : 'Микрофон',
          onTap: onMute,
        ),
        _BigCircleButton(
          icon: Icons.call_end_rounded,
          background: Colors.red,
          label: 'Завершить',
          onTap: onHangUp,
        ),
        _BigCircleButton(
          icon: speaker ? Icons.volume_up_rounded : Icons.volume_down_rounded,
          background: speaker ? Colors.white : Colors.white.withOpacity(0.12),
          iconColor: speaker ? Colors.black : Colors.white,
          label: speaker ? 'Громк. связь' : 'Динамик',
          onTap: onSpeaker,
        ),
      ],
    );
  }
}

class _BigCircleButton extends StatelessWidget {
  const _BigCircleButton({
    required this.icon,
    required this.background,
    required this.label,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final Color background;
  final String label;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 68,
              height: 68,
              child: Icon(icon, color: iconColor ?? Colors.white, size: 30),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ],
    );
  }
}
