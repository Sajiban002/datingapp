import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image/image.dart' as img;

import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/media_limits.dart';

/// Загруженный файл не прошёл по ограничениям (слишком большой и т.п.).
class MediaTooLargeException implements Exception {
  MediaTooLargeException(this.message);
  final String message;
  @override
  String toString() => message;
}

class StorageService {
  static const String _tag = 'StorageService';

  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Приводит изображение к единому качеству и убирает EXIF/GPS:
  ///  • GIF не пережимаем (потеряли бы анимацию), но ограничиваем по размеру;
  ///  • остальные — даунскейл до [MediaLimits.maxImageDimension] и JPEG.
  /// Бросает [MediaTooLargeException], если файл нельзя ужать в лимит.
  /// Возвращает (bytes, contentType, ext).
  Future<(Uint8List, String, String)> _sanitize(dynamic imageFile) async {
    Uint8List bytes;
    if (imageFile is File) {
      bytes = await imageFile.readAsBytes();
    } else if (imageFile is Uint8List) {
      bytes = imageFile;
    } else {
      throw Exception('Unsupported file type: ${imageFile.runtimeType}');
    }

    // GIF — оставляем как есть, но не даём залить гигантский файл.
    if (MediaLimits.isGif(bytes)) {
      if (bytes.length > MediaLimits.maxGifBytes) {
        throw MediaTooLargeException(
          'GIF слишком большой (${MediaLimits.mb(bytes.length)} МБ). '
          'Максимум ${MediaLimits.mb(MediaLimits.maxGifBytes)} МБ.',
        );
      }
      return (bytes, 'image/gif', 'gif');
    }

    // Декодируем → даунскейл → JPEG: единое качество + убирает EXIF/GPS.
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        final resized = _downscale(decoded, MediaLimits.maxImageDimension);
        final clean =
            img.encodeJpg(resized, quality: MediaLimits.jpegQuality);
        return (Uint8List.fromList(clean), 'image/jpeg', 'jpg');
      }
    } catch (_) {
      // Если не удалось декодировать — ниже сработает предохранитель.
    }

    if (bytes.length > MediaLimits.maxUploadBytes) {
      throw MediaTooLargeException(
        'Файл слишком большой (${MediaLimits.mb(bytes.length)} МБ).',
      );
    }
    return (bytes, 'image/jpeg', 'jpg');
  }

  /// Уменьшает изображение так, чтобы большая сторона была не больше [maxDim].
  img.Image _downscale(img.Image src, int maxDim) {
    final w = src.width;
    final h = src.height;
    if (w <= maxDim && h <= maxDim) return src;
    return w >= h
        ? img.copyResize(src, width: maxDim)
        : img.copyResize(src, height: maxDim);
  }

  Future<String?> uploadUserPhoto(String userId, dynamic imageFile) async {
    // Нормализация качества/размера снаружи try — чтобы сообщение об
    // ограничении (слишком большой GIF/файл) дошло до пользователя.
    final (bytes, contentType, ext) = await _sanitize(imageFile);
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'photo_$timestamp.$ext';
      final ref = _storage.ref().child('users/$userId/photos/$fileName');

      final uploadTask = ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );

      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      AppLogger.e(_tag, 'uploadUserPhoto failed', error: e);
      return null;
    }
  }

  Future<String?> uploadCoverImage(String userId, dynamic imageFile) async {
    // Нормализуем как и обычные фото: единое качество + лимит размера.
    final (bytes, contentType, ext) = await _sanitize(imageFile);
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'cover_$timestamp.$ext';
      final ref = _storage.ref().child('users/$userId/cover/$fileName');

      final uploadTask = ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );

      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      AppLogger.e(_tag, 'uploadCoverImage failed', error: e);
      return null;
    }
  }

  Future<String?> uploadVerificationDocument(String userId, dynamic imageFile, String documentType) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '${documentType}_$timestamp.jpg';
      final ref = _storage.ref().child('users/$userId/verification/$fileName');

      UploadTask uploadTask;

      if (kIsWeb) {
        if (imageFile is Uint8List) {
          uploadTask = ref.putData(
            imageFile,
            SettableMetadata(contentType: 'image/jpeg'),
          );
        } else {
          throw Exception('Unsupported file type for web: ${imageFile.runtimeType}');
        }
      } else {
        if (imageFile is File) {
          uploadTask = ref.putFile(
            imageFile,
            SettableMetadata(contentType: 'image/jpeg'),
          );
        } else if (imageFile is Uint8List) {
          uploadTask = ref.putData(
            imageFile,
            SettableMetadata(contentType: 'image/jpeg'),
          );
        } else {
          throw Exception('Unsupported file type: ${imageFile.runtimeType}');
        }
      }

      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      AppLogger.e(_tag, 'uploadVerificationDocument failed', error: e);
      return null;
    }
  }

  Future<bool> deleteUserPhoto(String photoUrl) async {
    try {
      final ref = _storage.refFromURL(photoUrl);
      await ref.delete();
      return true;
    } catch (e) {
      AppLogger.e(_tag, 'deleteUserPhoto failed', error: e);
      return false;
    }
  }

  Future<bool> deleteAllUserPhotos(String userId) async {
    try {
      final photosRef = _storage.ref().child('users/$userId/photos');
      final listResult = await photosRef.listAll();

      for (var item in listResult.items) {
        await item.delete();
      }
      return true;
    } catch (e) {
      AppLogger.e(_tag, 'deleteAllUserPhotos failed', error: e);
      return false;
    }
  }

  Future<bool> deleteCoverImage(String userId) async {
    try {
      final coverRef = _storage.ref().child('users/$userId/cover');
      final listResult = await coverRef.listAll();

      for (var item in listResult.items) {
        await item.delete();
      }
      return true;
    } catch (e) {
      AppLogger.e(_tag, 'deleteCoverImage failed', error: e);
      return false;
    }
  }

  Future<List<String>> getUserPhotos(String userId) async {
    try {
      final photosRef = _storage.ref().child('users/$userId/photos');
      final listResult = await photosRef.listAll();

      List<String> photoUrls = [];
      for (var item in listResult.items) {
        final url = await item.getDownloadURL();
        photoUrls.add(url);
      }
      return photoUrls;
    } catch (e) {
      AppLogger.e(_tag, 'getUserPhotos failed', error: e);
      return [];
    }
  }

  Future<int> getUserDataSize(String userId) async {
    try {
      int totalSize = 0;

      final photosRef = _storage.ref().child('users/$userId/photos');
      final photosList = await photosRef.listAll();
      for (var item in photosList.items) {
        final metadata = await item.getMetadata();
        totalSize += metadata.size ?? 0;
      }

      final coverRef = _storage.ref().child('users/$userId/cover');
      final coverList = await coverRef.listAll();
      for (var item in coverList.items) {
        final metadata = await item.getMetadata();
        totalSize += metadata.size ?? 0;
      }

      return totalSize;
    } catch (e) {
      AppLogger.e(_tag, 'getUserDataSize failed', error: e);
      return 0;
    }
  }

  Future<Map<String, dynamic>> getStorageInfo() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        return {
          'userId': 'none',
          'totalFiles': 0,
          'totalSize': 0,
          'totalSizeMB': '0.00',
        };
      }

      int totalFiles = 0;
      int totalSize = 0;

      final photosRef = _storage.ref().child('users/${user.uid}/photos');
      final photosList = await photosRef.listAll();
      totalFiles += photosList.items.length;

      for (var item in photosList.items) {
        final metadata = await item.getMetadata();
        totalSize += metadata.size ?? 0;
      }

      final coverRef = _storage.ref().child('users/${user.uid}/cover');
      final coverList = await coverRef.listAll();
      totalFiles += coverList.items.length;

      for (var item in coverList.items) {
        final metadata = await item.getMetadata();
        totalSize += metadata.size ?? 0;
      }

      return {
        'userId': user.uid,
        'totalFiles': totalFiles,
        'totalSize': totalSize,
        'totalSizeMB': (totalSize / 1024 / 1024).toStringAsFixed(2),
      };
    } catch (e) {
      AppLogger.e(_tag, 'getStorageInfo failed', error: e);
      return {};
    }
  }

  Future<bool> deleteAllUserData(String userId) async {
    try {
      final userRef = _storage.ref().child('users/$userId');
      final listResult = await userRef.listAll();

      for (var prefix in listResult.prefixes) {
        final subList = await prefix.listAll();
        for (var item in subList.items) {
          await item.delete();
        }
      }

      for (var item in listResult.items) {
        await item.delete();
      }

      return true;
    } catch (e) {
      AppLogger.e(_tag, 'deleteAllUserData failed', error: e);
      return false;
    }
  }
}
