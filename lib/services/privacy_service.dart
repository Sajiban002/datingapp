

import 'package:cloud_firestore/cloud_firestore.dart';

class PrivacySettings {
  const PrivacySettings({
    this.hideFromCards = false,
    this.allowCalls = true,
    this.allowPhotos = true,
    this.allowVoice = true,
    this.showOnline = true,
    this.showActivity = true,
  });

  final bool hideFromCards;
  final bool allowCalls;
  final bool allowPhotos;
  final bool allowVoice;

  /// Показывать ли другим статус «в сети». Если выключено — пользователь
  /// всегда выглядит офлайн.
  final bool showOnline;

  /// Показывать ли индикатор «печатает…» собеседнику.
  final bool showActivity;

  factory PrivacySettings.fromMap(Map<String, dynamic>? data) {
    final priv = data?['privacy'];
    if (priv is! Map) return const PrivacySettings();
    return PrivacySettings(
      hideFromCards: priv['hideFromCards'] == true,
      allowCalls: priv['allowCalls'] != false,
      allowPhotos: priv['allowPhotos'] != false,
      allowVoice: priv['allowVoice'] != false,
      showOnline: priv['showOnline'] != false,
      showActivity: priv['showActivity'] != false,
    );
  }

  Map<String, dynamic> toMap() => {
        'hideFromCards': hideFromCards,
        'allowCalls': allowCalls,
        'allowPhotos': allowPhotos,
        'allowVoice': allowVoice,
        'showOnline': showOnline,
        'showActivity': showActivity,
      };

  PrivacySettings copyWith({
    bool? hideFromCards,
    bool? allowCalls,
    bool? allowPhotos,
    bool? allowVoice,
    bool? showOnline,
    bool? showActivity,
  }) {
    return PrivacySettings(
      hideFromCards: hideFromCards ?? this.hideFromCards,
      allowCalls: allowCalls ?? this.allowCalls,
      allowPhotos: allowPhotos ?? this.allowPhotos,
      allowVoice: allowVoice ?? this.allowVoice,
      showOnline: showOnline ?? this.showOnline,
      showActivity: showActivity ?? this.showActivity,
    );
  }
}

class PrivacyService {
  PrivacyService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Stream<PrivacySettings> watch(String uid) {
    return _db.collection('users').doc(uid).snapshots().map(
          (doc) => PrivacySettings.fromMap(doc.data()),
        );
  }

  Future<PrivacySettings> get(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    return PrivacySettings.fromMap(doc.data());
  }

  Future<void> update(String uid, PrivacySettings settings) {
    return _db.collection('users').doc(uid).set(
      {'privacy': settings.toMap()},
      SetOptions(merge: true),
    );
  }
}
