
import 'package:firebase_storage/firebase_storage.dart';

String formatStorageError(Object error, {required String kind}) {
  if (error is FirebaseException && error.plugin == 'firebase_storage') {
    switch (error.code) {
      case 'unauthorized':
        return 'Нет прав на загрузку $kind. '
            'Проверь, что в Firebase задеплоены storage.rules '
            '(`firebase deploy --only storage`).';
      case 'canceled':
        return 'Загрузка $kind отменена.';
      case 'quota-exceeded':
        return 'Закончилось место в хранилище. Попробуй позже.';
      case 'retry-limit-exceeded':
        return 'Не удалось загрузить $kind: проблемы с сетью. '
            'Проверь интернет и попробуй снова.';
      case 'invalid-format':
      case 'invalid-argument':
        return 'Файл $kind в неподдерживаемом формате.';
      default:
        return 'Не удалось отправить $kind: ${error.message ?? error.code}';
    }
  }
  return 'Не удалось отправить $kind: $error';
}
