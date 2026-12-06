# Spark

Мобильное приложение для знакомств на Flutter и Firebase. Дипломный проект (AITU College, программная инженерия).

*A Flutter + Firebase dating app: swipes, real-time chat, voice and video calls, group rooms, a map of people nearby, subscriptions, document verification, server-side photo moderation and an admin panel.*

## Возможности

**Знакомства**
- Лента анкет со свайпами, лайки и взаимные совпадения
- Заявки в друзья и поиск по имени пользователя
- Карта людей рядом с учётом геолокации и настроек приватности
- Профиль с фотоальбомом, обложкой, рамками аватара и любимой музыкой (Last.fm)

**Общение**
- Личные чаты в реальном времени: фото, голосовые сообщения, видеокружки, стикеры
- Голосовые и видеозвонки на WebRTC
- Комнаты для группового общения
- Статус «в сети», режим «Не беспокоить», отключение уведомлений по чатам

**Безопасность**
- Верификация личности по документу с ручной проверкой модератором
- Серверная модерация фото: Cloud Function проверяет каждое загруженное изображение через Google Cloud Vision SafeSearch, удаляет запрещённое и банит аккаунт после трёх нарушений
- Защита от перебора паролей и от спама, блокировка пользователей, жалобы
- Правила доступа Firestore и Storage

**Монетизация**
- Подписка: экран оплаты (paywall) и оформление заказа

**Админ-панель** (отдельная точка входа `lib/admin_main.dart`)
- Пользователи, жалобы, модерация, очередь верификации, мониторинг автомодерации

## Стек

| Часть | Технологии |
| --- | --- |
| Мобильное приложение | Flutter (Dart 3), Provider |
| Бэкенд | Firebase Auth, Cloud Firestore, Firebase Storage, Cloud Functions (Node.js) |
| Звонки | WebRTC (`flutter_webrtc`) |
| Карты и геолокация | Google Maps, Mapbox, geolocator |
| Внешние API | Google Cloud Vision, Last.fm |
| Тесты | `flutter_test` |

## Структура

```
lib/
  main.dart           приложение
  admin_main.dart     админ-панель
  pages/              экраны
  services/           работа с Firebase и внешними API
  models/             модели данных
  widgets/ theme/     интерфейс
  config/             ключи (*.example.dart — шаблоны)
functions/            Cloud Functions: серверная модерация фото
firestore.rules       правила доступа к базе
storage.rules         правила доступа к файлам
test/                 модульные тесты
```

## Запуск

Нужны Flutter 3.x, аккаунт Firebase и Firebase CLI.

```bash
git clone https://github.com/Sajiban002/datingapp.git
cd datingapp
flutter pub get

# подключить свой проект Firebase
dart pub global activate flutterfire_cli
flutterfire configure

# создать файлы с ключами по шаблонам
cp lib/config/map_config.example.dart    lib/config/map_config.dart
cp lib/config/lastfm_config.example.dart lib/config/lastfm_config.dart
cp lib/config/vision_config.example.dart lib/config/vision_config.dart

flutter run
```

Файлы с ключами и настройки Firebase не хранятся в репозитории (см. `.gitignore`).

Развёртывание серверной модерации описано в [functions/README.md](functions/README.md).

## Тесты

```bash
flutter test
```

## Автор

Батыр — [github.com/Sajiban002](https://github.com/Sajiban002)

## Лицензия

© 2026 Batyr (Sajiban002). Все права защищены.

Код открыт для просмотра как портфолио. Копировать, распространять или выдавать этот проект за свой без письменного разрешения автора нельзя.
