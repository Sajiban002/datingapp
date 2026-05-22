import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;

enum CropShape { square, banner, free }

class CropResult {
  const CropResult({required this.bytes, this.file});
  final Uint8List bytes;
  final File? file;
}

class ImageCropperPage extends StatefulWidget {
  const ImageCropperPage({
    super.key,
    required this.imageProvider,
    this.initialShape = CropShape.square,
    this.allowShapeChange = true,
    this.title = 'Обрезать фото',
  });

  final ImageProvider imageProvider;
  final CropShape initialShape;
  final bool allowShapeChange;
  final String title;

  static Future<CropResult?> show({
    required BuildContext context,
    required ImageProvider provider,
    CropShape initialShape = CropShape.square,
    bool allowShapeChange = true,
    String title = 'Обрезать фото',
  }) {
    return Navigator.of(context).push<CropResult>(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => ImageCropperPage(
          imageProvider: provider,
          initialShape: initialShape,
          allowShapeChange: allowShapeChange,
          title: title,
        ),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: child,
        ),
      ),
    );
  }

  @override
  State<ImageCropperPage> createState() => _ImageCropperPageState();
}

class _ImageCropperPageState extends State<ImageCropperPage> {
  ui.Image? _uiImage;
  Uint8List? _rawBytes;
  late CropShape _shape;
  bool _processing = false;
  String? _error;

  // Layout (set in build)
  Rect _imageRect = Rect.zero;   // image bounds inside the viewport
  Rect _cropRect = Rect.zero;    // current crop rectangle
  Size _viewport = Size.zero;    // available area for image+crop

  // Minimum handle area
  static const double _minSide = 60;

  @override
  void initState() {
    super.initState();
    _shape = widget.initialShape;
    _loadImage();
  }

  Future<void> _loadImage() async {
    try {
      final stream = widget.imageProvider.resolve(ImageConfiguration.empty);
      final completer = Completer<ui.Image>();
      late ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
        stream.removeListener(listener);
      }, onError: (e, _) {
        if (!completer.isCompleted) completer.completeError(e);
      });
      stream.addListener(listener);
      final ui.Image image = await completer.future;

      // Also grab raw bytes so we can use the `image` package for cropping.
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted) return;
      setState(() {
        _uiImage = image;
        _rawBytes = byteData?.buffer.asUint8List();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось загрузить изображение');
    }
  }

  double? get _aspect {
    switch (_shape) {
      case CropShape.square:
        return 1;
      case CropShape.banner:
        return 16 / 9;
      case CropShape.free:
        return null;
    }
  }

  /// Compute image+crop layout for a viewport.
  void _layout(Size viewport) {
    if (_uiImage == null) return;
    _viewport = viewport;

    final imgW = _uiImage!.width.toDouble();
    final imgH = _uiImage!.height.toDouble();

    // Fit image inside viewport
    final scale =
        (viewport.width / imgW).clamp(0.0, double.infinity);
    final scaleH = viewport.height / imgH;
    final s = scale < scaleH ? scale : scaleH;
    final dispW = imgW * s;
    final dispH = imgH * s;
    final left = (viewport.width - dispW) / 2;
    final top = (viewport.height - dispH) / 2;
    final newImageRect = Rect.fromLTWH(left, top, dispW, dispH);

    if (_cropRect == Rect.zero ||
        _imageRect == Rect.zero ||
        _imageRect.size != newImageRect.size) {
      _cropRect = _initialCropFor(newImageRect);
    } else {
      // Re-fit current crop into the new image bounds
      _cropRect = _clampToImage(_cropRect, newImageRect);
    }
    _imageRect = newImageRect;
  }

  Rect _initialCropFor(Rect imageRect) {
    final aspect = _aspect;
    if (aspect == null) {
      // free — inset 8% from the image
      final inset = imageRect.shortestSide * 0.05;
      return imageRect.deflate(inset);
    }
    double w = imageRect.width * 0.9;
    double h = w / aspect;
    if (h > imageRect.height * 0.9) {
      h = imageRect.height * 0.9;
      w = h * aspect;
    }
    final left = imageRect.left + (imageRect.width - w) / 2;
    final top = imageRect.top + (imageRect.height - h) / 2;
    return Rect.fromLTWH(left, top, w, h);
  }

  Rect _clampToImage(Rect r, Rect bounds) {
    double w = r.width.clamp(_minSide, bounds.width);
    double h = r.height.clamp(_minSide, bounds.height);
    double l = r.left.clamp(bounds.left, bounds.right - w);
    double t = r.top.clamp(bounds.top, bounds.bottom - h);
    return Rect.fromLTWH(l, t, w, h);
  }

  void _onShapeChanged(CropShape s) {
    setState(() {
      _shape = s;
      _cropRect = _initialCropFor(_imageRect);
    });
  }

  // ---------- Gesture handling ----------

  _CropHandle? _activeHandle;
  late Rect _gestureStartRect;
  late Offset _gestureStartPos;

  void _onPanStart(DragStartDetails d) {
    _gestureStartPos = d.localPosition;
    _gestureStartRect = _cropRect;
    _activeHandle = _hitTest(d.localPosition);
    HapticFeedback.selectionClick();
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final h = _activeHandle;
    if (h == null) return;
    final dx = d.localPosition.dx - _gestureStartPos.dx;
    final dy = d.localPosition.dy - _gestureStartPos.dy;
    final r = _resize(_gestureStartRect, h, dx, dy);
    setState(() {
      _cropRect = _clampToImage(r, _imageRect);
    });
  }

  void _onPanEnd(DragEndDetails _) {
    _activeHandle = null;
  }

  _CropHandle? _hitTest(Offset p) {
    const r = 28.0;
    final rect = _cropRect;
    bool near(Offset o) => (p - o).distance <= r;
    if (near(rect.topLeft)) return _CropHandle.topLeft;
    if (near(rect.topRight)) return _CropHandle.topRight;
    if (near(rect.bottomLeft)) return _CropHandle.bottomLeft;
    if (near(rect.bottomRight)) return _CropHandle.bottomRight;
    if (near(Offset(rect.center.dx, rect.top))) return _CropHandle.top;
    if (near(Offset(rect.center.dx, rect.bottom))) return _CropHandle.bottom;
    if (near(Offset(rect.left, rect.center.dy))) return _CropHandle.left;
    if (near(Offset(rect.right, rect.center.dy))) return _CropHandle.right;
    if (rect.inflate(-4).contains(p)) return _CropHandle.move;
    return null;
  }

  Rect _resize(Rect start, _CropHandle h, double dx, double dy) {
    double l = start.left, t = start.top, r = start.right, b = start.bottom;
    switch (h) {
      case _CropHandle.move:
        l += dx; r += dx; t += dy; b += dy;
        break;
      case _CropHandle.left:
        l = (l + dx).clamp(_imageRect.left, r - _minSide);
        break;
      case _CropHandle.right:
        r = (r + dx).clamp(l + _minSide, _imageRect.right);
        break;
      case _CropHandle.top:
        t = (t + dy).clamp(_imageRect.top, b - _minSide);
        break;
      case _CropHandle.bottom:
        b = (b + dy).clamp(t + _minSide, _imageRect.bottom);
        break;
      case _CropHandle.topLeft:
        l = (l + dx).clamp(_imageRect.left, r - _minSide);
        t = (t + dy).clamp(_imageRect.top, b - _minSide);
        break;
      case _CropHandle.topRight:
        r = (r + dx).clamp(l + _minSide, _imageRect.right);
        t = (t + dy).clamp(_imageRect.top, b - _minSide);
        break;
      case _CropHandle.bottomLeft:
        l = (l + dx).clamp(_imageRect.left, r - _minSide);
        b = (b + dy).clamp(t + _minSide, _imageRect.bottom);
        break;
      case _CropHandle.bottomRight:
        r = (r + dx).clamp(l + _minSide, _imageRect.right);
        b = (b + dy).clamp(t + _minSide, _imageRect.bottom);
        break;
    }
    var rect = Rect.fromLTRB(l, t, r, b);
    final aspect = _aspect;
    if (aspect != null && h != _CropHandle.move) {
      rect = _enforceAspect(rect, h, aspect, start);
    }
    return rect;
  }

  Rect _enforceAspect(
      Rect rect, _CropHandle h, double aspect, Rect start) {
    final w = rect.width;
    final h2 = rect.height;
    final wantW = h2 * aspect;
    final wantH = w / aspect;
    double l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
    switch (h) {
      case _CropHandle.topLeft:
        if (w / h2 > aspect) {
          l = r - wantW;
        } else {
          t = b - wantH;
        }
        break;
      case _CropHandle.topRight:
        if (w / h2 > aspect) {
          r = l + wantW;
        } else {
          t = b - wantH;
        }
        break;
      case _CropHandle.bottomLeft:
        if (w / h2 > aspect) {
          l = r - wantW;
        } else {
          b = t + wantH;
        }
        break;
      case _CropHandle.bottomRight:
        if (w / h2 > aspect) {
          r = l + wantW;
        } else {
          b = t + wantH;
        }
        break;
      case _CropHandle.left:
      case _CropHandle.right:
        final cy = start.center.dy;
        t = cy - wantH / 2;
        b = cy + wantH / 2;
        break;
      case _CropHandle.top:
      case _CropHandle.bottom:
        final cx = start.center.dx;
        l = cx - wantW / 2;
        r = cx + wantW / 2;
        break;
      default:
        break;
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  // ---------- Output ----------

  Future<void> _confirm() async {
    if (_processing || _uiImage == null || _rawBytes == null) return;
    setState(() => _processing = true);
    try {
      final decoded = img.decodeImage(_rawBytes!);
      if (decoded == null) throw 'decode failed';

      final sx = decoded.width / _imageRect.width;
      final sy = decoded.height / _imageRect.height;
      final cropX = ((_cropRect.left - _imageRect.left) * sx).round();
      final cropY = ((_cropRect.top - _imageRect.top) * sy).round();
      final cropW = (_cropRect.width * sx).round();
      final cropH = (_cropRect.height * sy).round();

      final cropped = img.copyCrop(
        decoded,
        x: cropX.clamp(0, decoded.width - 1),
        y: cropY.clamp(0, decoded.height - 1),
        width: cropW.clamp(1, decoded.width - cropX),
        height: cropH.clamp(1, decoded.height - cropY),
      );
      final encoded = Uint8List.fromList(img.encodeJpg(cropped, quality: 92));
      if (!mounted) return;
      Navigator.pop(context, CropResult(bytes: encoded));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось обрезать')),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : _uiImage == null
                      ? const Center(
                          child: CircularProgressIndicator(
                              color: Colors.white))
                      : LayoutBuilder(
                          builder: (ctx, c) {
                            _layout(Size(c.maxWidth, c.maxHeight));
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: _onPanStart,
                              onPanUpdate: _onPanUpdate,
                              onPanEnd: _onPanEnd,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Positioned.fromRect(
                                    rect: _imageRect,
                                    child: RawImage(
                                      image: _uiImage,
                                      fit: BoxFit.fill,
                                    ),
                                  ),
                                  CustomPaint(
                                    painter: _CropOverlayPainter(
                                      cropRect: _cropRect,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            if (widget.allowShapeChange) _buildShapePicker(),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Сбросить',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: () => setState(() {
              _cropRect = _initialCropFor(_imageRect);
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildShapePicker() {
    Widget chip(CropShape s, IconData icon, String label) {
      final active = _shape == s;
      return GestureDetector(
        onTap: () => _onShapeChanged(s),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white12,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 15,
                  color: active ? Colors.black : Colors.white70),
              const SizedBox(width: 6),
              Text(label,
                  style: GoogleFonts.poppins(
                    color: active ? Colors.black : Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          chip(CropShape.free, Icons.crop_free_rounded, 'Свободно'),
          chip(CropShape.square, Icons.crop_square_rounded, '1:1'),
          chip(CropShape.banner, Icons.crop_16_9_rounded, '16:9'),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed:
                  _processing ? null : () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Отмена'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _processing ? null : _confirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _processing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.black, strokeWidth: 2),
                    )
                  : const Text('Готово',
                      style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

enum _CropHandle {
  move,
  topLeft, topRight, bottomLeft, bottomRight,
  top, bottom, left, right,
}

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter({required this.cropRect});
  final Rect cropRect;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    // Dim outside crop rect with even-odd path
    final dim = Paint()..color = Colors.black.withOpacity(0.55);
    final path = Path()
      ..addRect(full)
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, dim);

    // Frame
    final frame = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRect(cropRect, frame);

    // Rule-of-thirds grid
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final dx = cropRect.width / 3;
    final dy = cropRect.height / 3;
    for (var i = 1; i <= 2; i++) {
      canvas.drawLine(
        Offset(cropRect.left + dx * i, cropRect.top),
        Offset(cropRect.left + dx * i, cropRect.bottom),
        grid,
      );
      canvas.drawLine(
        Offset(cropRect.left, cropRect.top + dy * i),
        Offset(cropRect.right, cropRect.top + dy * i),
        grid,
      );
    }

    // Corner brackets
    final corner = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const len = 18.0;
    final c = cropRect;
    void l(Offset a, Offset b) => canvas.drawLine(a, b, corner);
    l(c.topLeft, c.topLeft + const Offset(len, 0));
    l(c.topLeft, c.topLeft + const Offset(0, len));
    l(c.topRight, c.topRight + const Offset(-len, 0));
    l(c.topRight, c.topRight + const Offset(0, len));
    l(c.bottomLeft, c.bottomLeft + const Offset(len, 0));
    l(c.bottomLeft, c.bottomLeft + const Offset(0, -len));
    l(c.bottomRight, c.bottomRight + const Offset(-len, 0));
    l(c.bottomRight, c.bottomRight + const Offset(0, -len));

    // Edge midpoint indicators
    final mid = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const midLen = 22.0;
    canvas.drawLine(
      Offset(c.center.dx - midLen / 2, c.top),
      Offset(c.center.dx + midLen / 2, c.top),
      mid,
    );
    canvas.drawLine(
      Offset(c.center.dx - midLen / 2, c.bottom),
      Offset(c.center.dx + midLen / 2, c.bottom),
      mid,
    );
    canvas.drawLine(
      Offset(c.left, c.center.dy - midLen / 2),
      Offset(c.left, c.center.dy + midLen / 2),
      mid,
    );
    canvas.drawLine(
      Offset(c.right, c.center.dy - midLen / 2),
      Offset(c.right, c.center.dy + midLen / 2),
      mid,
    );
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect;
}
