
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

Future<TaskSnapshot> uploadLocalFile(
  Reference ref,
  String localPath,
  SettableMetadata metadata,
) async {
  final file = File(localPath);
  if (!await file.exists()) {
    throw StateError('Локальный файл исчез');
  }
  return ref.putFile(file, metadata);
}

Future<void> deleteLocalFile(String path) async {
  try {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  } catch (_) {
    
  }
}
