
import 'package:firebase_storage/firebase_storage.dart';

Future<TaskSnapshot> uploadLocalFile(
  Reference ref,
  String localPath,
  SettableMetadata metadata,
) async {
  throw UnsupportedError(
    'uploadLocalFile недоступен на web — используй putData с байтами.',
  );
}

Future<void> deleteLocalFile(String path) async {
}
