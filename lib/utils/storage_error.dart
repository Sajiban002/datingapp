
import 'package:firebase_storage/firebase_storage.dart';

String formatStorageError(Object error, {required String kind}) {
  if (error is FirebaseException && error.plugin == 'firebase_storage') {
    switch (error.code) {
      case 'unauthorized':
        return 'Не удалось загрузить $kind. Попробуйте ещё раз.';
      case 'canceled':
        return 'Загрузка $kind отменена.';
      case 'quota-exceeded':
        return 'Закончилось место в хранилище. Попробуйте позже.';
      case 'retry-limit-exceeded':
        return 'Не удалось загрузить $kind. Проверьте интернет и '
            'попробуйте снова.';
      case 'invalid-format':
      case 'invalid-argument':
        return 'Файл $kind в неподдерживаемом формате.';
      default:
        return 'Не удалось отправить $kind. Попробуйте позже.';
    }
  }
  return 'Не удалось отправить $kind. Попробуйте позже.';
}
