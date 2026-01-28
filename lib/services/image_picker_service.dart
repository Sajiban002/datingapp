import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';

class ImagePickerService {
  final ImagePicker _picker = ImagePicker();

  Future<dynamic> pickImageFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (pickedFile == null) return null;

      if (kIsWeb) {
        final bytes = await pickedFile.readAsBytes();
        return Uint8List.fromList(bytes);
      } else {
        return File(pickedFile.path);
      }
    } catch (e) {
      print('Ошибка при выборе изображения: $e');
      return null;
    }
  }

  Future<dynamic> pickImageFromCamera() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (pickedFile == null) return null;

      if (kIsWeb) {
        final bytes = await pickedFile.readAsBytes();
        return Uint8List.fromList(bytes);
      } else {
        return File(pickedFile.path);
      }
    } catch (e) {
      print('Ошибка при создании фото: $e');
      return null;
    }
  }

  Future<List<dynamic>> pickMultipleImages({int maxImages = 6}) async {
    try {
      final List<XFile> pickedFiles = await _picker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (pickedFiles.isEmpty) return [];

      final selectedFiles = pickedFiles.take(maxImages).toList();
      final List<dynamic> result = [];

      for (final file in selectedFiles) {
        if (kIsWeb) {
          final bytes = await file.readAsBytes();
          result.add(Uint8List.fromList(bytes));
        } else {
          result.add(File(file.path));
        }
      }

      return result;
    } catch (e) {
      print('Ошибка при выборе нескольких изображений: $e');
      return [];
    }
  }
}