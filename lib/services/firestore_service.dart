import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/like_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/models/chat_model.dart';
import 'package:firebase_auth/firebase_auth.dart' as auth;

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String _usersCollection = 'users';
  final String _swipesCollection = 'swipes';
  final String _matchesCollection = 'matches';
  final String _likeRequestsCollection = 'like_requests';
  final String _chatsCollection = 'chats';
  final String _messagesCollection = 'messages';

  Future<void> createUserRecord(auth.User user, String name) async {
    final userRecord = UserModel(
      uid: user.uid,
      name: name,
      isProfileComplete: false,
      createdAt: DateTime.now(),
      lastActive: DateTime.now(),
    );
    await _db.collection(_usersCollection).doc(user.uid).set(userRecord.toFirestore(), SetOptions(merge: true));
  }

  Future<UserModel?> getUserProfile(String uid) async {
    try {
      final docSnapshot = await _db.collection(_usersCollection).doc(uid).get();
      if (docSnapshot.exists) {
        return UserModel.fromFirestore(docSnapshot);
      }
      return null;
    } catch (e) {
      print("Ошибка при получении профиля пользователя: $e");
      return null;
    }
  }

  Future<void> updateUserProfile(String uid, Map<String, dynamic> data) async {
    await _db.collection(_usersCollection).doc(uid).update(data);
  }

  Stream<List<UserModel>> getProfilesForSwipe(String currentUserId) {
    return _db
        .collection(_usersCollection)
        .doc(currentUserId)
        .collection(_swipesCollection)
        .snapshots()
        .asyncMap((swipesSnapshot) async {
      final swipedUserIds = swipesSnapshot.docs.map((doc) => doc.id).toList();
      final excludedIds = [currentUserId, ...swipedUserIds];
      
      Query<Map<String, dynamic>> query = _db.collection(_usersCollection)
                                             .where('isProfileComplete', isEqualTo: true);
      
      if (excludedIds.isNotEmpty) {
        final queryableExcludedIds = excludedIds.length > 10 
            ? excludedIds.sublist(0, 10) 
            : excludedIds;
        query = query.where(FieldPath.documentId, whereNotIn: queryableExcludedIds);
      }
      
      final usersSnapshot = await query.limit(20).get();

      return usersSnapshot.docs
          .map((doc) => UserModel.fromFirestore(doc))
          .toList();
    });
  }
  
  Future<void> recordSwipe(
    String currentUserId,
    String swipedUserId,
    bool isLiked, {
    bool isSuperLiked = false,
  }) async {
    try {
      await _db
          .collection(_usersCollection)
          .doc(currentUserId)
          .collection(_swipesCollection)
          .doc(swipedUserId)
          .set({
        'isLiked': isLiked,
        'isSuperLiked': isSuperLiked,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print("Ошибка при записи свайпа: $e");
    }
  }
  
  Future<bool> checkForMatch(String currentUserId, String swipedUserId) async {
    return false;
  }

  Future<void> createMatchRecord(String userId1, String userId2) async {
  }

  Stream<UserModel> getUserProfileStream(String userId) {
    return _db.collection(_usersCollection).doc(userId).snapshots().map((snapshot) {
      if (snapshot.exists) {
        return UserModel.fromFirestore(snapshot);
      } else {
        throw Exception('User with ID $userId not found');
      }
    });
  }

  Future<void> updateUserMood(String userId, MoodStatus newMood) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'currentMood': newMood.toString().split('.').last,
      });
    } catch (e) {
      print("Ошибка при обновлении настроения: $e");
    }
  }

  
  Future<void> sendLikeRequest(String senderId, String receiverId) async {
    try {
      final query = await _db
          .collection(_likeRequestsCollection)
          .where('senderId', isEqualTo: senderId)
          .where('receiverId', isEqualTo: receiverId)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        await _db.collection(_likeRequestsCollection).add({
          'senderId': senderId,
          'receiverId': receiverId,
          'status': 'pending',
          'timestamp': FieldValue.serverTimestamp(),
        });
        print("✅ Запрос успешно отправлен от $senderId к $receiverId");
      } else {
        print("⚠️ Запрос уже существует");
      }
    } catch (e) {
      print("❌ Ошибка при отправке запроса: $e");
      rethrow;
    }
  }

  Stream<List<LikeRequestModel>> getIncomingLikeRequestsStream(String receiverId) {
    return _db
        .collection(_likeRequestsCollection)
        .where('receiverId', isEqualTo: receiverId)
        .where('status', isEqualTo: 'pending')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .asyncMap((snapshot) async {
          print("📨 Получено ${snapshot.docs.length} запросов для пользователя $receiverId");
          
          final requests = <LikeRequestModel>[];
          for (final doc in snapshot.docs) {
            try {
              final data = doc.data();
              final senderId = data['senderId'] as String?;
              
              if (senderId == null || senderId.isEmpty) {
                print("⚠️ Пропускаем запрос ${doc.id}: отсутствует senderId");
                continue;
              }

              final senderProfile = await getUserProfile(senderId);
              
              if (senderProfile == null) {
                print("⚠️ Пропускаем запрос ${doc.id}: профиль отправителя $senderId не найден");
                continue;
              }

              final request = LikeRequestModel.fromFirestore(doc, senderProfile.toFirestore());
              requests.add(request);
              
              print("✅ Обработан запрос от ${senderProfile.name ?? 'Unknown'}");
            } catch (e) {
              print("❌ Ошибка обработки запроса ${doc.id}: $e");
            }
          }
          
          print("📋 Всего обработано запросов: ${requests.length}");
          return requests;
        });
  }

  Future<void> acceptLikeRequest(String requestId, String senderId, String receiverId) async {
    try {
      print("🔄 Принятие запроса: $requestId");
      
      final chatRef = await _db.collection(_chatsCollection).add({
        'participants': [senderId, receiverId],
        'lastMessage': 'Начните общение!',
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': {
          senderId: 0,
          receiverId: 0,
        },
        'createdAt': FieldValue.serverTimestamp(),
      });

      final senderData = await getUserProfile(senderId);
      final receiverData = await getUserProfile(receiverId);

      await chatRef.update({
        'participantsData': {
          senderId: {
            'name': senderData?.name ?? 'Пользователь',
            'avatarUrl': senderData?.avatarUrl ?? '',
          },
          receiverId: {
            'name': receiverData?.name ?? 'Пользователь',
            'avatarUrl': receiverData?.avatarUrl ?? '',
          },
        },
      });

      await _db.collection(_likeRequestsCollection).doc(requestId).delete();
      
      print("✅ Чат успешно создан с ID: ${chatRef.id}");
    } catch (e) {
      print("❌ Ошибка при принятии запроса: $e");
      rethrow;
    }
  }

  Future<void> declineLikeRequest(String requestId) async {
    try {
      await _db.collection(_likeRequestsCollection).doc(requestId).delete();
      print("✅ Запрос $requestId отклонён");
    } catch (e) {
      print("❌ Ошибка при отклонении запроса: $e");
    }
  }


  Stream<List<ChatModel>> getChatsStream(String userId) {
    return _db
        .collection(_chatsCollection)
        .where('participants', arrayContains: userId)
        .orderBy('lastMessageTimestamp', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => ChatModel.fromFirestore(doc))
              .toList();
        });
  }

  Stream<List<MessageModel>> getMessagesStream(String chatId) {
    return _db
        .collection(_chatsCollection)
        .doc(chatId)
        .collection(_messagesCollection)
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => MessageModel.fromFirestore(doc))
              .toList();
        });
  }

  Future<void> sendMessage(String chatId, String senderId, String text) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final chatDoc = await chatRef.get();
      
      if (!chatDoc.exists) {
        throw Exception('Чат не найден');
      }

      final chatData = chatDoc.data()!;
      final participants = List<String>.from(chatData['participants']);
      final receiverId = participants.firstWhere((id) => id != senderId);

      await chatRef.collection(_messagesCollection).add({
        'senderId': senderId,
        'text': text,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      final currentUnreadCount = Map<String, int>.from(chatData['unreadCount'] ?? {});
      currentUnreadCount[receiverId] = (currentUnreadCount[receiverId] ?? 0) + 1;
      currentUnreadCount[senderId] = 0;

      await chatRef.update({
        'lastMessage': text.length > 50 ? '${text.substring(0, 50)}...' : text,
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
        'unreadCount': currentUnreadCount,
      });
    } catch (e) {
      print("Ошибка при отправке сообщения: $e");
      rethrow;
    }
  }

  Future<void> markMessagesAsRead(String chatId, String userId) async {
    try {
      final chatRef = _db.collection(_chatsCollection).doc(chatId);
      final messagesSnapshot = await chatRef
          .collection(_messagesCollection)
          .where('senderId', isNotEqualTo: userId)
          .where('isRead', isEqualTo: false)
          .get();

      final batch = _db.batch();
      for (final doc in messagesSnapshot.docs) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();

      final chatDoc = await chatRef.get();
      if (chatDoc.exists) {
        final unreadCount = Map<String, int>.from(chatDoc.data()!['unreadCount'] ?? {});
        unreadCount[userId] = 0;
        await chatRef.update({'unreadCount': unreadCount});
      }
    } catch (e) {
      print("Ошибка при отметке сообщений как прочитанных: $e");
    }
  }


  Future<List<UserModel>> getAllUsersWithLocation(String currentUserId) async {
    try {
      final querySnapshot = await _db
          .collection(_usersCollection)
          .where('location', isNotEqualTo: null)
          .get();

      return querySnapshot.docs
          .map((doc) => UserModel.fromFirestore(doc))
          .where((user) => user.uid != currentUserId)
          .toList();
    } catch (e) {
      print("Ошибка при получении пользователей для карты: $e");
      return [];
    }
  }

  Future<void> updateUserAvatar(String userId, String avatarUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'avatarUrl': avatarUrl,
      });
    } catch (e) {
      print("Ошибка при обновлении аватарки: $e");
      rethrow;
    }
  }

  Future<void> updateUserCoverImage(String userId, String coverUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'coverImageUrl': coverUrl,
      });
    } catch (e) {
      print("Ошибка при обновлении обложки: $e");
      rethrow;
    }
  }

  Future<void> addPhotoToAlbum(String userId, String photoUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'photoAlbum': FieldValue.arrayUnion([photoUrl]),
      });
    } catch (e) {
      print("Ошибка при добавлении фото в альбом: $e");
      rethrow;
    }
  }

  Future<void> removePhotoFromAlbum(String userId, String photoUrl) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'photoAlbum': FieldValue.arrayRemove([photoUrl]),
      });
    } catch (e) {
      print("Ошибка при удалении фото из альбома: $e");
      rethrow;
    }
  }

  Future<void> updateUserAbout(String userId, String about) async {
    try {
      await _db.collection(_usersCollection).doc(userId).update({
        'about': about,
      });
    } catch (e) {
      print("Ошибка при обновлении описания: $e");
      rethrow;
    }
  }
}