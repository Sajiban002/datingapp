
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/utils/storage_local_upload.dart';

class ChatPhotoUploadResult {
  ChatPhotoUploadResult({required this.url});
  final String url;
}

class ChatPhotoService {
  ChatPhotoService({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  static const _tag = 'ChatPhotoService';
  final FirebaseStorage _storage;
  final ImagePicker _picker = ImagePicker();

  Future<XFile?> pickFromGallery() async {
    return _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
  }

  Future<XFile?> pickFromCamera() async {
    return _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
  }

  Future<ChatPhotoUploadResult> upload({
    required XFile file,
    String? chatId,
    String? roomId,
  }) async {
    assert((chatId == null) ^ (roomId == null),
        'Нужен ровно один из chatId/roomId');
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anon';
    final folder = chatId != null ? 'chats/$chatId' : 'rooms/$roomId';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_'
        '${const Uuid().v4()}.jpg';
    final storagePath = 'chat_photos/$folder/$fileName';

    try {
      final ref = _storage.ref(storagePath);
      final metadata = SettableMetadata(
        contentType: 'image/jpeg',
        customMetadata: {'uploader': uid},
      );

      late final TaskSnapshot task;
      if (kIsWeb) {
        final Uint8List bytes = await file.readAsBytes();
        task = await ref.putData(bytes, metadata);
      } else {
        task = await uploadLocalFile(ref, file.path, metadata);
      }
      final url = await task.ref.getDownloadURL();
      AppLogger.i(_tag, 'upload ok: $storagePath');
      return ChatPhotoUploadResult(url: url);
    } catch (e, st) {
      AppLogger.e(_tag, 'upload failed', error: e, stackTrace: st);
      rethrow;
    }
  }
}
