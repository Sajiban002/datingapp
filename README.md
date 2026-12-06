# Spark

A cross-platform dating app built with Flutter and Firebase. Diploma project (AITU College, Software Engineering).

## Features

**Matching**
- Swipe-based profile feed with likes and mutual matches
- Friend requests and search by username
- Map of nearby users, respecting location and privacy settings
- Profiles with photo album, cover image, avatar frames and music taste (Last.fm)

**Communication**
- Real-time one-to-one chat: photos, voice messages, video notes, stickers
- Voice and video calls over WebRTC
- Group rooms
- Online presence, Do Not Disturb mode, per-chat mute

**Trust and safety**
- Identity verification by ID document with manual review
- Server-side image moderation: a Cloud Function checks every upload with Google Cloud Vision SafeSearch, deletes violating files and suspends the account after three strikes
- Login throttling, spam protection, user blocking and reports
- Firestore and Storage security rules

**Monetization**
- Subscription paywall and checkout flow

**Admin panel** (separate entry point `lib/admin_main.dart`)
- User management, reports, moderation queue, verification queue, auto-moderation monitoring

## Tech stack

| Layer | Technologies |
| --- | --- |
| Mobile app | Flutter (Dart 3), Provider |
| Backend | Firebase Auth, Cloud Firestore, Firebase Storage, Cloud Functions (Node.js) |
| Calls | WebRTC (`flutter_webrtc`) |
| Maps and location | Google Maps, Mapbox, geolocator |
| External APIs | Google Cloud Vision, Last.fm |
| Testing | `flutter_test` |

## Project structure

```
lib/
  main.dart           app entry point
  admin_main.dart     admin panel entry point
  pages/              screens
  services/           Firebase and external API services
  models/             data models
  widgets/ theme/     UI components and theming
  config/             API keys (*.example.dart are templates)
functions/            Cloud Functions: server-side image moderation
firestore.rules       Firestore security rules
storage.rules         Storage security rules
test/                 unit tests
```

## Getting started

Requirements: Flutter 3.x, a Firebase project, Firebase CLI.

```bash
git clone https://github.com/Sajiban002/datingapp.git
cd datingapp
flutter pub get

# connect your Firebase project
dart pub global activate flutterfire_cli
flutterfire configure

# create key files from the templates
cp lib/config/map_config.example.dart    lib/config/map_config.dart
cp lib/config/lastfm_config.example.dart lib/config/lastfm_config.dart
cp lib/config/vision_config.example.dart lib/config/vision_config.dart

flutter run
```

Key files and Firebase configuration are excluded from the repository (see `.gitignore`).

Deployment of the moderation function is described in [functions/README.md](functions/README.md).

## Tests

```bash
flutter test
```

## License

Copyright (c) 2026 Sajiban002. All rights reserved.

The source code is published for portfolio review only. Copying, redistributing or presenting this project as your own without written permission is not allowed.
