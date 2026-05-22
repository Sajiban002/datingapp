
import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:dating_app/services/video_note_service.dart';

class VideoNoteRecorder extends StatefulWidget {
  const VideoNoteRecorder({super.key});

  @override
  State<VideoNoteRecorder> createState() => _VideoNoteRecorderState();
}

class _VideoNoteRecorderState extends State<VideoNoteRecorder>
    with SingleTickerProviderStateMixin {
  final VideoNoteService _service = VideoNoteService();

  bool _initializing = true;
  String? _error;
  bool _permPermanentlyDenied = false;

  bool _isRecording = false;
  bool _locked = false;
  Offset? _holdStart;
  double _dragDx = 0;
  double _dragDy = 0;

  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _init();
  }

  Future<void> _init() async {
    try {
      await _service.initialize();
      if (!mounted) return;
      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      final permDenied = await _service.isPermissionPermanentlyDenied();
      setState(() {
        _initializing = false;
        _permPermanentlyDenied = permDenied;
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pulse.dispose();
    _service.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    if (_isRecording || !_service.isInitialized) return;
    try {
      await _service.start();
      _elapsed = Duration.zero;
      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() {
          _elapsed = _service.currentDuration;
        });
        if (_elapsed >= kMaxVideoNoteDuration) {
          _stopAndReturn();
        }
      });
      setState(() {
        _isRecording = true;
      });
    } catch (e) {
      _toast('Не удалось начать запись: $e');
    }
  }

  Future<void> _stopAndReturn() async {
    if (!_isRecording) return;
    _ticker?.cancel();
    try {
      final result = await _service.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _locked = false;
      });
      Navigator.of(context).pop(result);
    } catch (e) {
      _toast('Не удалось сохранить: $e');
      Navigator.of(context).pop(null);
    }
  }

  Future<void> _cancelRecording() async {
    _ticker?.cancel();
    await _service.cancel();
    if (!mounted) return;
    setState(() {
      _isRecording = false;
      _locked = false;
      _elapsed = Duration.zero;
    });
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  void _onTapDown(TapDownDetails d) {
    _holdStart = d.globalPosition;
    _dragDx = 0;
    _dragDy = 0;
    _startRecording();
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (!_isRecording || _locked) return;
    final start = _holdStart;
    if (start == null) return;
    final dx = d.globalPosition.dx - start.dx;
    final dy = d.globalPosition.dy - start.dy;
    setState(() {
      _dragDx = dx;
      _dragDy = dy;
    });
    if (dy < -90) {
      setState(() {
        _locked = true;
        _dragDx = 0;
        _dragDy = 0;
      });
    } else if (dx < -90) {
      _cancelRecording();
    }
  }

  void _onTapUp(TapUpDetails _) => _onRelease();
  void _onTapCancel() => _onRelease();

  void _onRelease() {
    if (_locked) return;
    if (_isRecording) {
      _stopAndReturn();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _initializing
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : _error != null
                ? _buildError()
                : _buildContent(),
      ),
    );
  }

  Widget _buildError() {
    final isPermErr = _permPermanentlyDenied ||
        (_error?.toLowerCase().contains('разрешен') == true) ||
        (_error?.toLowerCase().contains('permission') == true);

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.videocam_off_rounded,
              color: Colors.white70, size: 52),
          const SizedBox(height: 18),
          Text(
            isPermErr
                ? 'Нет доступа к камере или микрофону'
                : 'Не удалось открыть камеру',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isPermErr
                ? 'Разрешите доступ к камере и микрофону\nв настройках приложения, затем попробуйте снова.'
                : 'Убедитесь, что камера не используется\nдругим приложением.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 24),
          if (isPermErr)
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.of(context).pop(null);
                await openAppSettings();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: const Icon(Icons.settings_outlined, size: 16),
              label: const Text('Открыть настройки'),
            ),
          if (isPermErr) const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(null),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: Colors.white24),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return Stack(
      children: [
        Positioned.fill(child: _buildPreview()),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: _buildTopBar(),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 24,
          child: _buildBottomBar(),
        ),
      ],
    );
  }

  Widget _buildPreview() {
    final c = _service.controller;
    if (c == null || !c.value.isInitialized) {
      return const SizedBox();
    }
    return LayoutBuilder(
      builder: (context, cons) {
        final size =
            math.min(cons.maxWidth, cons.maxHeight) * 0.78;
        return Center(
          child: ClipOval(
            child: SizedBox(
              width: size,
              height: size,
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: c.value.previewSize?.height ?? size,
                  height: c.value.previewSize?.width ?? size,
                  child: CameraPreview(c),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        IconButton(
          onPressed: () async {
            await _cancelRecording();
            if (!mounted) return;
            Navigator.of(context).pop(null);
          },
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          tooltip: 'Закрыть',
        ),
        const Spacer(),
        if (_isRecording)
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, __) => Row(
              children: [
                Opacity(
                  opacity: 0.4 + 0.6 * _pulse.value,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatDuration(_elapsed),
                  style: const TextStyle(
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        IconButton(
          onPressed: _isRecording
              ? null
              : () async {
                  await _service.switchCamera();
                  if (mounted) setState(() {});
                },
          icon: const Icon(Icons.cameraswitch_rounded,
              color: Colors.white),
          tooltip: 'Сменить камеру',
        ),
      ],
    );
  }

  Widget _buildBottomBar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_isRecording && !_locked) _buildHints(),
        const SizedBox(height: 14),
        _buildRecordButton(),
        const SizedBox(height: 14),
        Text(
          _isRecording
              ? (_locked
                  ? 'Запись идёт. Нажмите ⏹, чтобы отправить'
                  : 'Удерживайте, чтобы записать')
              : 'Удерживайте кнопку для записи',
          style: TextStyle(
            color: Colors.white.withOpacity(0.85),
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  Widget _buildHints() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _hintChip(Icons.arrow_back_rounded, '← отменить',
              opacity: (_dragDx < 0 ? (-_dragDx / 90).clamp(0.0, 1.0) : 0.6)),
          _hintChip(Icons.arrow_upward_rounded, '↑ заблокировать',
              opacity: (_dragDy < 0 ? (-_dragDy / 90).clamp(0.0, 1.0) : 0.6)),
        ],
      ),
    );
  }

  Widget _hintChip(IconData icon, String label, {double opacity = 0.6}) {
    return Opacity(
      opacity: opacity.clamp(0.35, 1.0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordButton() {
    if (_locked) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _circleButton(
            icon: Icons.delete_outline_rounded,
            color: Colors.white,
            background: Colors.white.withOpacity(0.12),
            onTap: () {
              _cancelRecording();
            },
          ),
          const SizedBox(width: 28),
          _circleButton(
            icon: Icons.stop_rounded,
            color: Colors.white,
            background: Colors.redAccent,
            big: true,
            onTap: _stopAndReturn,
          ),
        ],
      );
    }

    final scale = _isRecording ? 1.18 : 1.0;
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onPanUpdate: _onPanUpdate,
      onPanEnd: (_) => _onRelease(),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 180),
        scale: scale,
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isRecording ? Colors.redAccent : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            _isRecording
                ? Icons.fiber_manual_record_rounded
                : Icons.videocam_rounded,
            color: _isRecording ? Colors.white : Colors.black87,
            size: 32,
          ),
        ),
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required Color color,
    required Color background,
    required VoidCallback onTap,
    bool big = false,
  }) {
    final s = big ? 70.0 : 52.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: background,
        ),
        child: Icon(icon, color: color, size: big ? 32 : 22),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }
}

Future<VideoNoteRecordingResult?> openVideoNoteRecorder(
    BuildContext context) async {
  return Navigator.of(context).push<VideoNoteRecordingResult?>(
    PageRouteBuilder(
      opaque: true,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => const VideoNoteRecorder(),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ),
  );
}
