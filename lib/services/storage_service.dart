import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image/image.dart' as img;

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Удаляет метаданные (включая GPS-геолокацию EXIF) из фото перед загрузкой.
  /// GIF не трогаем (пере-кодирование убило бы анимацию) — у них и нет GPS.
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

    // GIF — оставляем как есть.
    if (bytes.length > 3 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return (bytes, 'image/gif', 'gif');
    }

    // Декодируем и пере-кодируем в JPEG — это полностью убирает EXIF/GPS.
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        final clean = img.encodeJpg(decoded, quality: 90);
        return (Uint8List.fromList(clean), 'image/jpeg', 'jpg');
      }
    } catch (_) {
      // Если не удалось — грузим оригинал.
    }
    return (bytes, 'image/jpeg', 'jpg');
  }

  Future<String?> uploadUserPhoto(String userId, dynamic imageFile) async {
    try {
      final (bytes, contentType, ext) = await _sanitize(imageFile);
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
      print('Error uploading user photo: $e');
      return null;
    }
  }

  Future<String?> uploadCoverImage(String userId, dynamic imageFile) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'cover_$timestamp.jpg';
      final ref = _storage.ref().child('users/$userId/cover/$fileName');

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
      print('Error uploading cover image: $e');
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
      print('Error uploading verification document: $e');
      return null;
    }
  }

  Future<bool> deleteUserPhoto(String photoUrl) async {
    try {
      final ref = _storage.refFromURL(photoUrl);
      await ref.delete();
      return true;
    } catch (e) {
      print('Error deleting user photo: $e');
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
      print('Error deleting all user photos: $e');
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
      print('Error deleting cover image: $e');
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
      print('Error getting user photos: $e');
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
      print('Error getting user data size: $e');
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
      print('Error getting storage info: $e');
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
      print('Error deleting all user data: $e');
      return false;
    }
  }
}