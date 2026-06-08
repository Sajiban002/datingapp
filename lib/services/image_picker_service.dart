import 'dart:io';
import 'dart:typed_data';

import 'package:dating_app/utils/media_limits.dart';
import 'package:dating_app/widgets/image_cropper_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class ImagePickerService {
  final ImagePicker _picker = ImagePicker();

  Future<bool> _requestCameraPermission() async {
    if (kIsWeb) return true;
    final status = await Permission.camera.status;
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }
    final result = await Permission.camera.request();
    return result.isGranted;
  }

  Future<bool> _requestGalleryPermission() async {
    if (kIsWeb) return true;
    if (Platform.isAndroid) {
      // image_picker использует системный Photo Picker, которому разрешение
      // на хранилище не требуется. На старых Android (до 13) пробуем запросить
      // photos/storage, но НЕ блокируем выбор — пикер откроется в любом случае.
      try {
        if (!await Permission.photos.isGranted) {
          await Permission.photos.request();
        }
        if (!await Permission.storage.isGranted) {
          await Permission.storage.request();
        }
      } catch (_) {}
      return true;
    }
    return true;
  }

  Future<dynamic> pickImageFromGallery() async {
    if (!await _requestGalleryPermission()) return null;
    return _pick(ImageSource.gallery);
  }

  Future<dynamic> pickImageFromCamera() async {
    if (!await _requestCameraPermission()) return null;
    return _pick(ImageSource.camera);
  }

  /// Выбор GIF без пересжатия (иначе анимация теряется).
  /// Возвращает File (mobile) или Uint8List (web), либо null.
  /// Может вернуть [notGifSentinel] (выбран не-GIF) или [gifTooLargeSentinel]
  /// (GIF больше [MediaLimits.maxGifBytes]).
  Future<dynamic> pickGif() async {
    if (!await _requestGalleryPermission()) return null;
    try {
      // Без maxWidth/maxHeight/imageQuality — иначе image_picker пересжимает
      // и анимация GIF теряется.
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return null;
      final isGif = picked.name.toLowerCase().endsWith('.gif') ||
          picked.mimeType == 'image/gif';
      if (!isGif) return notGifSentinel;
      final bytes = await picked.readAsBytes();
      if (bytes.length > MediaLimits.maxGifBytes) {
        return gifTooLargeSentinel;
      }
      if (kIsWeb) {
        return Uint8List.fromList(bytes);
      }
      return File(picked.path);
    } catch (_) {
      return null;
    }
  }

  /// Маркер «выбран не-GIF файл».
  static const Object notGifSentinel = 'NOT_GIF';

  /// Маркер «GIF слишком большой».
  static const Object gifTooLargeSentinel = 'GIF_TOO_LARGE';

  Future<dynamic> _pick(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null) return null;
      if (kIsWeb) {
        return Uint8List.fromList(await picked.readAsBytes());
      }
      return File(picked.path);
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> pickAndCrop({
    required BuildContext context,
    required ImageSource source,
    CropShape shape = CropShape.square,
    bool allowShapeChange = false,
    String title = 'Обрезать фото',
  }) async {
    if (source == ImageSource.camera) {
      if (!await _requestCameraPermission()) return null;
    } else {
      if (!await _requestGalleryPermission()) return null;
    }

    final raw = await _pick(source);
    if (raw == null) return null;
    if (!context.mounted) return null;

    ImageProvider provider;
    if (raw is File) {
      provider = FileImage(raw);
    } else if (raw is Uint8List) {
      provider = MemoryImage(raw);
    } else {
      return null;
    }

    final result = await ImageCropperPage.show(
      context: context,
      provider: provider,
      initialShape: shape,
      allowShapeChange: allowShapeChange,
      title: title,
    );
    if (result == null) return null;

    if (kIsWeb) return result.bytes;

    final dir = await getTemporaryDirectory();
    final filename =
        'crop_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File(p.join(dir.path, filename));
    await file.writeAsBytes(result.bytes);
    return file;
  }

  Future<List<dynamic>> pickMultipleImages({int maxImages = 6}) async {
    try {
      final pickedFiles = await _picker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (pickedFiles.isEmpty) return [];
      final selected = pickedFiles.take(maxImages).toList();
      final List<dynamic> result = [];
      for (final f in selected) {
        if (kIsWeb) {
          result.add(Uint8List.fromList(await f.readAsBytes()));
        } else {
          result.add(File(f.path));
        }
      }
      return result;
    } catch (_) {
      return [];
    }
  }
}
