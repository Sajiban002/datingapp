import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'package:dating_app/services/video_note_service.dart';

typedef VideoNoteRecorded = void Function(VideoNoteRecordingResult result);

/// Кнопка видео-кружка с записью «по зажатию», как в Telegram.
///
/// Зажал — пошла запись (с живым превью кружком). Тянешь вверх — фиксируешь
/// (запись без удержания), тянешь влево — отмена, отпустил — отправка.
class HoldToRecordVideoButton extends StatefulWidget {
  const HoldToRecordVideoButton({
    super.key,
    required this.canRecord,
    required this.onRecorded,
    this.onBlockedTap,
    this.onHint,
    this.onError,
    this.size = 44,
    this.iconColor,
  });

  /// Можно ли записывать прямо сейчас (например, верифицирован и не идёт
  /// загрузка прошлого кружка). Если false — зажатие игнорируется, по нажатию
  /// зовётся [onBlockedTap].
  final bool canRecord;

  /// Готовый кружок (после отпускания/стоп). Родитель грузит и отправляет.
  final VideoNoteRecorded onRecorded;

  /// Нажали, когда запись недоступна (например, не пройдена верификация).
  final VoidCallback? onBlockedTap;

  /// Короткий тап вместо удержания — подсказываем, что надо зажать.
  final VoidCallback? onHint;

  /// Текст ошибки (нет доступа к камере/микрофону и т.п.).
  final void Function(String message)? onError;

  final double size;
  final Color? iconColor;

  @override
  State<HoldToRecordVideoButton> createState() =>
      _HoldToRecordVideoButtonState();
}

enum _Phase { idle, preparing, recording, locked }

class _HoldToRecordVideoButtonState extends State<HoldToRecordVideoButton> {
  VideoNoteService? _service;
  OverlayEntry? _overlay;
  Timer? _ticker;
  Timer? _holdDelay;

  /// Сколько надо удерживать, прежде чем начнётся запись (отсекает случайные
  /// тапы, чтобы не дёргать камеру и разрешения зря).
  static const Duration _holdToStart = Duration(milliseconds: 200);

  _Phase _phase = _Phase.idle;
  bool _pointerDown = false;
  bool _aborted = false;
  bool _locked = false;
  Offset _startPos = Offset.zero;
  Offset _drag = Offset.zero;
  Duration _elapsed = Duration.zero;

  static const double _cancelThreshold = -110; // тянем влево → отмена
  static const double _lockThreshold = -90; // тянем вверх → фиксация

  @override
  void dispose() {
    _ticker?.cancel();
    _holdDelay?.cancel();
    _removeOverlay();
    _service?.dispose();
    super.dispose();
  }

  // ── Жесты ────────────────────────────────────────────────────────────────
  void _onPointerDown(PointerDownEvent e) {
    if (_phase != _Phase.idle) return;
    if (!widget.canRecord) {
      widget.onBlockedTap?.call();
      return;
    }
    _pointerDown = true;
    _aborted = false;
    _locked = false;
    _startPos = e.position;
    _drag = Offset.zero;
    _elapsed = Duration.zero;
    // Небольшая задержка: короткий тап не должен запускать камеру.
    _holdDelay?.cancel();
    _holdDelay = Timer(_holdToStart, () {
      if (_pointerDown && _phase == _Phase.idle) _beginPreparing();
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_pointerDown) return;
    _drag = e.position - _startPos;
    if (_phase == _Phase.recording) {
      if (_drag.dy < _lockThreshold) {
        _lock();
      } else if (_drag.dx < _cancelThreshold) {
        _cancel();
        return;
      }
    }
    _overlay?.markNeedsBuild();
  }

  void _handleRelease() {
    _pointerDown = false;
    _holdDelay?.cancel();
    if (_locked) return; // зафиксировано — управляем кнопками в оверлее
    if (_phase == _Phase.idle) {
      // Это был короткий тап — подсказываем, что надо удерживать.
      widget.onHint?.call();
      return;
    }
    if (_phase == _Phase.preparing) {
      // Отпустили до готовности камеры — отменяем то, что начнётся.
      _aborted = true;
      return;
    }
    if (_phase == _Phase.recording) {
      _finish();
    }
  }

  // ── Запись ────────────────────────────────────────────────────────────────
  Future<void> _beginPreparing() async {
    _phase = _Phase.preparing;
    _service = VideoNoteService();
    _showOverlay();
    setState(() {});

    try {
      await _service!.initialize();
    } catch (e) {
      _phase = _Phase.idle;
      _removeOverlay();
      await _service?.dispose();
      _service = null;
      if (mounted) setState(() {});
      widget.onError?.call(
          'Нет доступа к камере или микрофону. Разрешите его в настройках.');
      return;
    }

    // Палец уже отпущен/отменён, пока инициализировалась камера.
    if (!_pointerDown || _aborted) {
      _phase = _Phase.idle;
      _removeOverlay();
      await _service?.dispose();
      _service = null;
      if (mounted) setState(() {});
      return;
    }

    try {
      await _service!.start();
    } catch (_) {
      _phase = _Phase.idle;
      _removeOverlay();
      await _service?.dispose();
      _service = null;
      if (mounted) setState(() {});
      return;
    }

    _phase = _Phase.recording;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _elapsed = _service?.currentDuration ?? Duration.zero;
      if (_elapsed >= kMaxVideoNoteDuration) {
        _finish();
      } else {
        _overlay?.markNeedsBuild();
      }
    });
    if (mounted) setState(() {});
    _overlay?.markNeedsBuild();
  }

  void _lock() {
    _locked = true;
    _phase = _Phase.locked;
    _overlay?.markNeedsBuild();
  }

  Future<void> _finish() async {
    if (_phase != _Phase.recording && _phase != _Phase.locked) return;
    _ticker?.cancel();
    final service = _service;
    _phase = _Phase.idle;
    _locked = false;
    _removeOverlay();
    if (mounted) setState(() {});
    if (service == null) return;
    try {
      final result = await service.stop();
      if (result != null) widget.onRecorded(result);
    } catch (_) {
      // тихо — родитель ничего не получит, просто не отправит
    } finally {
      await service.dispose();
      _service = null;
    }
  }

  Future<void> _cancel() async {
    _ticker?.cancel();
    final service = _service;
    _phase = _Phase.idle;
    _locked = false;
    _pointerDown = false;
    _removeOverlay();
    if (mounted) setState(() {});
    if (service == null) return;
    try {
      await service.cancel();
    } catch (_) {}
    await service.dispose();
    _service = null;
  }

  // ── Оверлей с превью ───────────────────────────────────────────────────────
  void _showOverlay() {
    _removeOverlay();
    _overlay = OverlayEntry(builder: _buildOverlay);
    Overlay.of(context, rootOverlay: true).insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  Widget _buildOverlay(BuildContext context) {
    final media = MediaQuery.of(context);
    final service = _service;
    final preparing = _phase == _Phase.preparing;
    final cancelProgress =
        (_drag.dx < 0 ? (-_drag.dx / -_cancelThreshold) : 0.0).clamp(0.0, 1.0);

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !_locked, // в зафиксированном режиме нужны кнопки
        child: Container(
          color: Colors.black.withOpacity(0.55),
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                // Таймер
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _format(_elapsed),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Круглое превью
                Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.9),
                      width: 3,
                    ),
                  ),
                  child: ClipOval(
                    child: (preparing ||
                            service == null ||
                            service.controller == null ||
                            !service.controller!.value.isInitialized)
                        ? const ColoredBox(
                            color: Colors.black,
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            child: SizedBox(
                              width: service
                                      .controller!.value.previewSize?.height ??
                                  220,
                              height: service
                                      .controller!.value.previewSize?.width ??
                                  220,
                              child: CameraPreview(service.controller!),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 28),
                if (_locked)
                  _buildLockedControls()
                else
                  _buildHoldHints(cancelProgress),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHoldHints(double cancelProgress) {
    return Column(
      children: [
        Opacity(
          opacity: (0.5 + cancelProgress * 0.5).clamp(0.5, 1.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.arrow_back_rounded,
                  color: Colors.white.withOpacity(0.9), size: 18),
              const SizedBox(width: 6),
              Text(
                'Влево — отмена',
                style: TextStyle(color: Colors.white.withOpacity(0.9)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline_rounded,
                color: Colors.white.withOpacity(0.7), size: 16),
            const SizedBox(width: 6),
            Text(
              'Вверх — закрепить',
              style: TextStyle(color: Colors.white.withOpacity(0.7)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Отпустите, чтобы отправить',
          style: TextStyle(
            color: Colors.white.withOpacity(0.85),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildLockedControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _roundButton(
          icon: Icons.delete_outline_rounded,
          background: Colors.white.withOpacity(0.16),
          color: Colors.white,
          onTap: _cancel,
        ),
        const SizedBox(width: 28),
        _roundButton(
          icon: Icons.send_rounded,
          background: Colors.redAccent,
          color: Colors.white,
          big: true,
          onTap: _finish,
        ),
      ],
    );
  }

  Widget _roundButton({
    required IconData icon,
    required Color background,
    required Color color,
    required VoidCallback onTap,
    bool big = false,
  }) {
    final s = big ? 66.0 : 50.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(shape: BoxShape.circle, color: background),
        child: Icon(icon, color: color, size: big ? 30 : 22),
      ),
    );
  }

  String _format(Duration d) {
    final mm = d.inMinutes.toString().padLeft(2, '0');
    final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final active = _phase != _Phase.idle;
    final color = widget.iconColor ??
        Theme.of(context).colorScheme.onSurface.withOpacity(0.7);
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (_) => _handleRelease(),
      onPointerCancel: (_) {
        if (!_locked) _handleRelease();
      },
      child: AnimatedScale(
        scale: active ? 1.25 : 1.0,
        duration: const Duration(milliseconds: 160),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Icon(
            Icons.radio_button_checked_rounded,
            color: active ? Colors.redAccent : color,
            size: 24,
          ),
        ),
      ),
    );
  }
}
