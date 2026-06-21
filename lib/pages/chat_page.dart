
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dating_app/models/chat_model.dart';
import 'package:dating_app/models/friend_request_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/friends_service.dart';
import 'package:dating_app/utils/screen_security.dart';
import 'package:dating_app/utils/spam_guard.dart';
import 'package:dating_app/widgets/online_dot.dart';
import 'package:dating_app/pages/call_page.dart';
import 'package:dating_app/services/call_service.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/mute_service.dart';
import 'package:dating_app/services/chat_photo_service.dart';
import 'package:dating_app/services/image_picker_service.dart';
import 'package:dating_app/services/privacy_service.dart';
import 'package:dating_app/services/voice_message_service.dart';
import 'package:dating_app/widgets/image_cropper_page.dart';
import 'package:dating_app/widgets/message_actions_overlay.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/storage_error.dart';
import 'package:dating_app/theme/room_themes.dart';
import 'package:dating_app/services/video_note_service.dart';
import 'package:dating_app/widgets/report_user_sheet.dart';
import 'package:dating_app/widgets/sticker_picker_sheet.dart';
import 'package:dating_app/widgets/video_note_bubble.dart';
import 'package:dating_app/widgets/hold_to_record_video_button.dart';
import 'package:dating_app/widgets/voice_player_bubble.dart';
import 'package:dating_app/widgets/voice_recorder_button.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserAvatar,
  });

  final String chatId;
  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatar;

  /// The chatId currently visible on screen, or `null` if none. Used by
  /// `MainNavigationPage` to suppress the in-app banner for the chat you're
  /// already looking at.
  static String? visibleChatId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _firestoreService = FirestoreService();
  final _voiceService = VoiceMessageService();
  final _callService = CallService();
  final _moderationService = ModerationService();
  final _muteService = MuteService();
  final _privacyService = PrivacyService();
  final _messageController = TextEditingController();
  final _spamGuard = SpamGuard();
  final _scrollController = ScrollController();
  final _currentUserId = FirebaseAuth.instance.currentUser!.uid;
  bool _uploadingVoice = false;
  bool _uploadingVideoNote = false;
  bool _uploadingPhoto = false;
  bool _startingCall = false;
  bool _meVerified = false;
  bool _isBlocked = false;
  bool _isMuted = false;
  StreamSubscription<Set<String>>? _hiddenSub;
  StreamSubscription<bool>? _muteSub;

  bool _myShowActivity = true;
  bool _otherShowActivity = true;
  bool _strangerChat = false; // собеседник не в друзьях → фото размываем
  Timer? _typingStopTimer;
  DateTime _lastTypingPing = DateTime.fromMillisecondsSinceEpoch(0);

  String _themeId = 'default';

  @override
  void initState() {
    super.initState();
    ScreenSecurity.enable(); // запрет скриншотов личной переписки
    ChatPage.visibleChatId = widget.chatId;
    _firestoreService.markMessagesAsRead(widget.chatId, _currentUserId);
    _loadMyTheme();
    _loadMyVerification();
    _hiddenSub = _moderationService
        .watchHiddenUids(_currentUserId)
        .listen((set) {
      if (!mounted) return;
      setState(() => _isBlocked = set.contains(widget.otherUserId));
    });
    // Учитываем приватность: транслируем «печатает…» только если разрешено.
    _privacyService.get(_currentUserId).then((p) {
      if (mounted) _myShowActivity = p.showActivity;
    }).catchError((_) {});
    // Статус «прочитано» показываем, только если собеседник это разрешил.
    _privacyService.get(widget.otherUserId).then((p) {
      if (mounted) setState(() => _otherShowActivity = p.showActivity);
    }).catchError((_) {});
    // Если собеседник не в друзьях — его фото скрываем под размытием.
    FriendsService()
        .friendshipState(myUid: _currentUserId, otherUid: widget.otherUserId)
        .then((s) {
      if (mounted) {
        setState(() => _strangerChat = s != FriendshipState.friends);
      }
    }).catchError((_) {});
    _messageController.addListener(_onTypingChanged);
    _muteSub = _muteService
        .watchMuted(myUid: _currentUserId, otherUid: widget.otherUserId)
        .listen((muted) {
      if (!mounted) return;
      setState(() => _isMuted = muted);
    });
  }

  Future<void> _toggleMute() async {
    try {
      if (_isMuted) {
        await _muteService.unmute(
            myUid: _currentUserId, otherUid: widget.otherUserId);
      } else {
        await _muteService.mute(
            myUid: _currentUserId, otherUid: widget.otherUserId);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isMuted
              ? 'Уведомления включены'
              : 'Уведомления отключены'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (_) {}
  }

  Future<void> _loadMyVerification() async {
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final me = await _firestoreService.getUserProfile(_currentUserId);
        if (!mounted) return;
        setState(() => _meVerified = me?.hasVerificationBadge == true);
        return;
      } catch (_) {
        if (attempt == 0) {
          await Future.delayed(const Duration(seconds: 2));
        }
      }
    }
  }

  Future<void> _loadMyTheme() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .get();
      final data = snap.data();
      if (data == null) return;
      final map = data['chatThemes'];
      if (map is Map && map[widget.chatId] is String) {
        if (mounted) {
          setState(() => _themeId = map[widget.chatId] as String);
        }
      }
    } catch (_) {
    }
  }

  Future<void> _saveMyTheme(String themeId) async {
    setState(() => _themeId = themeId);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .set({
        'chatThemes': {widget.chatId: themeId},
      }, SetOptions(merge: true));
    } catch (_) {
    }
  }

  @override
  void dispose() {
    ScreenSecurity.disable();
    _typingStopTimer?.cancel();
    _firestoreService.setTyping(widget.chatId, _currentUserId, false);
    if (ChatPage.visibleChatId == widget.chatId) {
      ChatPage.visibleChatId = null;
    }
    _messageController.removeListener(_onTypingChanged);
    _hiddenSub?.cancel();
    _muteSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    _voiceService.dispose();
    _callService.dispose();
    super.dispose();
  }

  Future<void> _startVoiceCall() async {
    if (_startingCall) return;

    
    final peerPrivacy = await _privacyService.get(widget.otherUserId);
    if (!peerPrivacy.allowCalls) {
      _showPrivacyBlocked(
        feature: 'звонки',
        name: widget.otherUserName,
      );
      return;
    }

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Нужен доступ к микрофону, чтобы позвонить.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _startingCall = true);
    try {
      final me = await _firestoreService.getUserProfile(_currentUserId);
      final myName = me?.name ?? 'Пользователь';
      final myAvatar = me?.avatarUrl ?? '';

      final callId = await _callService.startCall(
        callerId: _currentUserId,
        callerName: myName,
        callerAvatar: myAvatar,
        calleeId: widget.otherUserId,
        calleeName: widget.otherUserName,
        calleeAvatar: widget.otherUserAvatar,
      );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CallPage(
            callId: callId,
            callService: _callService,
            incoming: false,
            peerName: widget.otherUserName,
            peerAvatar: widget.otherUserAvatar,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось начать звонок: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _startingCall = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    // Антиспам: ограничение частоты и защита от флуда повторами.
    final spam = _spamGuard.check(text);
    if (spam != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(spam),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    _messageController.clear();
    _typingStopTimer?.cancel();
    _firestoreService.setTyping(widget.chatId, _currentUserId, false);
    setState(() {});
    try {
      await _firestoreService.sendMessage(
        widget.chatId,
        _currentUserId,
        text,
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось отправить: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _pickAndSendSticker() async {
    final url = await showStickerPicker(context);
    if (url == null || !mounted) return;
    try {
      await _firestoreService.sendSticker(
        chatId: widget.chatId,
        senderId: _currentUserId,
        stickerUrl: url,
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось отправить стикер: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _sendVoice(String filePath, Duration duration) async {
    if (_uploadingVoice) return;

    
    final peerPrivacy = await _privacyService.get(widget.otherUserId);
    if (!peerPrivacy.allowVoice) {
      _showPrivacyBlocked(
        feature: 'голосовые сообщения',
        name: widget.otherUserName,
      );
      return;
    }

    setState(() => _uploadingVoice = true);
    try {
      final uploaded = await _voiceService.upload(
        localPath: filePath,
        duration: duration,
        chatId: widget.chatId,
      );
      await _firestoreService.sendVoiceMessage(
        chatId: widget.chatId,
        senderId: _currentUserId,
        voiceUrl: uploaded.url,
        durationMs: uploaded.duration.inMilliseconds,
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatStorageError(e, kind: 'голосовое')),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingVoice = false);
    }
  }

  Future<void> _uploadAndSendVideoNote(VideoNoteRecordingResult result) async {
    if (_uploadingVideoNote || !mounted) return;
    setState(() => _uploadingVideoNote = true);
    try {
      final uploader = VideoNoteService();
      final uploaded = await uploader.upload(
        localPath: result.filePath,
        duration: result.duration,
        chatId: widget.chatId,
        xfile: result.xfile,
      );
      await _firestoreService.sendVideoNote(
        chatId: widget.chatId,
        senderId: _currentUserId,
        videoUrl: uploaded.url,
        durationMs: uploaded.duration.inMilliseconds,
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatStorageError(e, kind: 'видео')),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingVideoNote = false);
    }
  }

  void _showVerifiedRequired(String featureName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Чтобы отправлять $featureName, нужна верификация. '
          'Открой профиль → «Верификация».',
        ),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showPrivacyBlocked({required String feature, required String name}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surface,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        duration: const Duration(seconds: 4),
        content: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.warning.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.do_not_disturb_on_outlined,
                  color: AppColors.warning, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$name не принимает $feature',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Пользователь отключил эту функцию в настройках приватности',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurface.withOpacity(0.6),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendPhoto() async {
    if (_uploadingPhoto) return;
    if (!_meVerified) {
      _showVerifiedRequired('фото');
      return;
    }

    
    final peerPrivacy = await _privacyService.get(widget.otherUserId);
    if (!peerPrivacy.allowPhotos) {
      _showPrivacyBlocked(
        feature: 'фото',
        name: widget.otherUserName,
      );
      return;
    }

    final imageService = ImagePickerService();
    final cropped = await imageService.pickAndCrop(
      context: context,
      source: ImageSource.gallery,
      shape: CropShape.free,
      allowShapeChange: true,
      title: 'Отправить фото',
    );
    if (cropped == null || !mounted) return;

    final picker = ChatPhotoService();
    final XFile file;
    if (cropped is File) {
      file = XFile(cropped.path);
    } else if (cropped is Uint8List) {
      file = XFile.fromData(cropped, name: 'photo.png', mimeType: 'image/png');
    } else {
      return;
    }
    setState(() => _uploadingPhoto = true);
    try {
      final uploaded = await picker.upload(
        file: file,
        chatId: widget.chatId,
      );
      await _firestoreService.sendImageMessage(
        chatId: widget.chatId,
        senderId: _currentUserId,
        imageUrl: uploaded.url,
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatStorageError(e, kind: 'фото')),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _confirmDeleteMessage(String messageId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить сообщение?'),
        content: const Text('Сообщение будет удалено у обоих собеседников.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _firestoreService.deleteMessage(
        chatId: widget.chatId,
        messageId: messageId,
        currentUserId: _currentUserId,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить: $e')),
      );
    }
  }

  void _showMessageActions({
    required Rect rect,
    required Widget bubble,
    required MessageModel message,
    required bool isMe,
  }) {
    final actions = <MessageAction>[];

    if (message.text.isNotEmpty && !message.isVoice && !message.isImage) {
      actions.add(MessageAction(
        icon: Icons.copy_rounded,
        label: 'Копировать',
        onTap: () {
          Clipboard.setData(ClipboardData(text: message.text));
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Скопировано'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 1),
            ),
          );
        },
      ));
    }

    if (isMe) {
      actions.add(MessageAction(
        icon: Icons.delete_outline_rounded,
        label: 'Удалить',
        destructive: true,
        onTap: () => _confirmDeleteMessage(message.id),
      ));
    } else {
      actions.add(MessageAction(
        icon: Icons.flag_outlined,
        label: 'Пожаловаться',
        destructive: true,
        onTap: () => _reportMessage(message),
      ));
    }

    MessageActionsOverlay.show(
      context: context,
      originRect: rect,
      bubble: bubble,
      actions: actions,
      isMe: isMe,
    );
  }

  void _onTypingChanged() {
    if (!_myShowActivity) return;
    final has = _messageController.text.trim().isNotEmpty;
    if (has) {
      final now = DateTime.now();
      if (now.difference(_lastTypingPing).inMilliseconds > 2000) {
        _lastTypingPing = now;
        _firestoreService.setTyping(widget.chatId, _currentUserId, true);
      }
      _typingStopTimer?.cancel();
      _typingStopTimer = Timer(const Duration(seconds: 3), () {
        _firestoreService.setTyping(widget.chatId, _currentUserId, false);
      });
    } else {
      _typingStopTimer?.cancel();
      _firestoreService.setTyping(widget.chatId, _currentUserId, false);
    }
  }

  Future<void> _reportMessage(MessageModel message) async {
    try {
      await _moderationService.reportMessage(
        reporterUid: _currentUserId,
        reportedUid: widget.otherUserId,
        chatId: widget.chatId,
        messageId: message.id,
        messageText: message.isImage
            ? '[изображение]'
            : (message.isVoice ? '[голосовое]' : message.text),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Жалоба на сообщение отправлена модератору'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось отправить жалобу: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openThemePicker() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Тема чата',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Выбор виден только тебе — у собеседника своя тема.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: roomThemes.map((t) {
                    final selected = t.id == _themeId;
                    return GestureDetector(
                      onTap: () => Navigator.pop(context, t.id),
                      child: Container(
                        width: 84,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: t.surfaceCard,
                          border: Border.all(
                            color: selected
                                ? AppColors.brand
                                : t.border,
                            width: selected ? 2 : 1,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: t.swatch,
                                shape: BoxShape.circle,
                                border: Border.all(color: t.border),
                              ),
                              child: Center(
                                child: Text(
                                  t.emoji,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              t.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: t.textColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              ),
            ),
          ),
        );
      },
    );
    if (picked != null && picked != _themeId) {
      await _saveMyTheme(picked);
    }
  }

  Future<void> _blockFromChat() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Заблокировать пользователя?'),
        content: Text(
          '${widget.otherUserName} больше не сможет '
          'видеть вашу анкету. Вы тоже не будете видеть его в ленте, '
          'поиске и чатах.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Заблокировать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _moderationService.blockUser(
        myUid: myUid,
        otherUid: widget.otherUserId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Пользователь заблокирован'),
      ));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось заблокировать: $e'),
      ));
    }
  }

  Future<void> _reportFromChat() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return;
    final pick = await showModalBottomSheet<ReportPick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const ReportUserSheet(),
    );
    if (pick == null || !mounted) return;
    try {
      await _moderationService.reportUser(
        reporterUid: myUid,
        reportedUid: widget.otherUserId,
        reason: pick.reason,
        comment: pick.comment,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Жалоба отправлена. Спасибо!'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось отправить жалобу: $e'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = roomThemeById(_themeId);
    return Scaffold(
      backgroundColor: theme.background,
      appBar: _buildAppBar(theme),
      body: _isBlocked
          ? _buildBlockedOverlay(theme)
          : Column(
              children: [
                Expanded(child: _buildMessagesList(theme)),
                _buildComposer(theme),
              ],
            ),
    );
  }

  Widget _buildBlockedOverlay(RoomTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block_rounded,
                size: 56, color: theme.subtleText),
            const SizedBox(height: 16),
            Text(
              'Сообщения от заблокированного пользователя',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: theme.textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Чтобы видеть и писать снова — разблокируй его в настройках профиля.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: theme.subtleText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(RoomTheme theme) {
    return AppBar(
      backgroundColor: theme.appBarBg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: theme.textColor,
      elevation: 0,
      titleSpacing: 0,
      iconTheme: IconThemeData(color: theme.textColor),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(widget.otherUserId)
                .snapshots(),
            builder: (context, snap) {
              final online = snap.hasData && snap.data!.exists
                  ? UserModel.fromFirestore(snap.data!).isOnlineNow
                  : false;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  _MiniAvatar(
                    url: widget.otherUserAvatar,
                    name: widget.otherUserName,
                    size: 34,
                  ),
                  if (online)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: OnlineDot(
                          size: 12, borderColor: theme.appBarBg),
                    ),
                ],
              );
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.otherUserName,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_isMuted) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.notifications_off_rounded,
                        size: 15,
                        color: theme.subtleText,
                      ),
                    ],
                  ],
                ),
                StreamBuilder<bool>(
                  stream: _firestoreService.watchTyping(
                      widget.chatId, widget.otherUserId),
                  builder: (context, snap) {
                    if (snap.data != true) return const SizedBox.shrink();
                    return Text(
                      'печатает…',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF2EE6A1),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Позвонить',
          icon: _startingCall
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(theme.textColor),
                  ),
                )
              : const Icon(Icons.call_outlined),
          onPressed: _startingCall ? null : _startVoiceCall,
        ),
        PopupMenuButton<String>(
          tooltip: 'Ещё',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            switch (v) {
              case 'theme':
                _openThemePicker();
                break;
              case 'mute':
                _toggleMute();
                break;
              case 'report':
                _reportFromChat();
                break;
              case 'block':
                _blockFromChat();
                break;
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'theme',
              child: Row(
                children: [
                  Icon(Icons.palette_outlined, size: 20),
                  SizedBox(width: 10),
                  Text('Тема чата'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'mute',
              child: Row(
                children: [
                  Icon(
                    _isMuted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Text(_isMuted
                      ? 'Включить уведомления'
                      : 'Не беспокоить'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'report',
              child: Row(
                children: [
                  Icon(Icons.flag_outlined, size: 20),
                  SizedBox(width: 10),
                  Text('Пожаловаться'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'block',
              child: Row(
                children: [
                  Icon(Icons.block_rounded, size: 20),
                  SizedBox(width: 10),
                  Text('Заблокировать'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildMessagesList(RoomTheme theme) {
    return StreamBuilder<List<MessageModel>>(
      stream: _firestoreService.getMessagesStream(widget.chatId),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(color: AppColors.brand),
          );
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Не получилось загрузить сообщения',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(color: theme.subtleText),
              ),
            ),
          );
        }
        final messages =
            (snap.data ?? []).where((m) => !m.deleted).toList();
        if (messages.isEmpty) return _buildEmptyState(theme);

        return NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (notification) {
            notification.disallowIndicator();
            return false;
          },
          child: Container(
            color: theme.background,
            child: ListView.builder(
            controller: _scrollController,
            reverse: true,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            itemCount: messages.length + 1,
            itemBuilder: (context, i) {
              if (i == messages.length) {
                return _buildConversationStart(theme, messages);
              }
              final m = messages[i];
              final isMe = m.senderId == _currentUserId;
              final prev = i + 1 < messages.length ? messages[i + 1] : null;
              final next = i - 1 >= 0 ? messages[i - 1] : null;

              final showDate = _shouldShowDate(m, prev);
            final groupWithPrev = prev != null &&
                prev.senderId == m.senderId &&
                m.timestamp
                        .toDate()
                        .difference(prev.timestamp.toDate())
                        .inMinutes
                        .abs() <
                    3;
            final groupWithNext = next != null &&
                next.senderId == m.senderId &&
                next.timestamp
                        .toDate()
                        .difference(m.timestamp.toDate())
                        .inMinutes
                        .abs() <
                    3;

              return _MessageEntry(
                key: ValueKey(m.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showDate) _buildDateDivider(m.timestamp.toDate(), theme),
                    _MessageBubble(
                      message: m,
                      isMe: isMe,
                      theme: theme,
                      groupTop: groupWithPrev,
                      groupBottom: groupWithNext,
                      blurUntilTap: !isMe && _strangerChat,
                      onLongPress: (!m.deleted)
                          ? (rect, bubble) => _showMessageActions(
                                rect: rect,
                                bubble: bubble,
                                message: m,
                                isMe: isMe,
                              )
                          : null,
                    ),
                    // Статус «доставлено / прочитано» под последним моим
                    // сообщением (если собеседник разрешил показывать активность).
                    if (i == 0 && isMe && _otherShowActivity && !m.deleted)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(
                              m.isRead
                                  ? Icons.done_all_rounded
                                  : Icons.done_rounded,
                              size: 14,
                              color: m.isRead
                                  ? const Color(0xFF4FC3F7)
                                  : theme.subtleText,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              m.isRead ? 'Прочитано' : 'Доставлено',
                              style: TextStyle(
                                  fontSize: 11, color: theme.subtleText),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
            ),
          ),
        );
      },
    );
  }

  Widget _buildConversationStart(
      RoomTheme theme, List<MessageModel> messages) {
    String label = 'Начало диалога';
    if (messages.isNotEmpty) {
      final oldest = messages.last.timestamp.toDate();
      final now = DateTime.now();
      final daysAgo = now.difference(oldest).inDays;
      if (daysAgo < 1) {
        label = 'Начало диалога · сегодня';
      } else if (daysAgo < 7) {
        label = 'Начало диалога · $daysAgo дн. назад';
      } else {
        label =
            'Начало диалога · ${DateFormat('d MMMM y', 'ru').format(oldest)}';
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: theme.surfaceCard,
              shape: BoxShape.circle,
              border: Border.all(color: theme.border),
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              size: 22,
              color: theme.subtleText,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: theme.subtleText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(RoomTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: theme.mineBubble,
                shape: BoxShape.circle,
                border: Border.all(color: theme.border),
              ),
              child: const Icon(
                Icons.waving_hand_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Поздоровайся первым',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: theme.textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Одно короткое сообщение — и разговор начнётся.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: theme.subtleText,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateDivider(DateTime date, RoomTheme theme) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final d = DateTime(date.year, date.month, date.day);
    final label = d == today
        ? 'Сегодня'
        : d == yesterday
            ? 'Вчера'
            : DateFormat('d MMMM', 'ru').format(date);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: theme.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: theme.subtleText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: Container(height: 1, color: theme.border)),
        ],
      ),
    );
  }

  bool _shouldShowDate(MessageModel current, MessageModel? prev) {
    if (prev == null) return true;
    final a = current.timestamp.toDate();
    final b = prev.timestamp.toDate();
    return a.year != b.year || a.month != b.month || a.day != b.day;
  }

  Widget _buildComposer(RoomTheme theme) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: theme.composerBg,
          border: Border(top: BorderSide(color: theme.border, width: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Стикеры',
              onPressed: _pickAndSendSticker,
              icon: Icon(Icons.emoji_emotions_outlined,
                  color: theme.subtleText),
            ),
            IconButton(
              tooltip: 'Фото',
              onPressed: _uploadingPhoto ? null : _pickAndSendPhoto,
              icon: _uploadingPhoto
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Icon(Icons.photo_outlined, color: theme.subtleText),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: _uploadingVideoNote
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: Padding(
                        padding: EdgeInsets.all(3),
                        child:
                            CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    )
                  : HoldToRecordVideoButton(
                      canRecord: _meVerified && !_uploadingVideoNote,
                      iconColor: theme.subtleText,
                      onBlockedTap: () =>
                          _showVerifiedRequired('видео-кружки'),
                      onHint: () {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Удерживайте кнопку, чтобы записать кружок'),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      onError: (msg) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      onRecorded: _uploadAndSendVideoNote,
                    ),
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                maxLines: 5,
                minLines: 1,
                textAlignVertical: TextAlignVertical.center,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(2000),
                ],
                style: GoogleFonts.inter(
                  fontSize: 14.5,
                  color: theme.textColor,
                ),
                cursorColor: AppColors.brand,
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: theme.surfaceCard,
                  hintText: 'Сообщение…',
                  counterText: '',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 14.5,
                    color: theme.subtleText,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: theme.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: theme.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide:
                        BorderSide(color: AppColors.brand, width: 1.2),
                  ),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            if (_uploadingVoice)
              const SizedBox(
                width: 40,
                height: 40,
                child: Padding(
                  padding: EdgeInsets.all(10),
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              )
            else
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _messageController,
                builder: (_, value, __) {
                  final hasText = value.text.trim().isNotEmpty;
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (c, anim) => ScaleTransition(
                      scale: anim,
                      child: FadeTransition(opacity: anim, child: c),
                    ),
                    child: hasText
                        ? Material(
                            key: const ValueKey('send'),
                            color: AppColors.brand,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _sendMessage,
                              child: const SizedBox(
                                width: 40,
                                height: 40,
                                child: Icon(Icons.send_rounded,
                                    size: 20, color: Colors.white),
                              ),
                            ),
                          )
                        : VoiceRecorderButton(
                            key: const ValueKey('mic'),
                            color: AppColors.brand,
                            onRecorded: _sendVoice,
                            onPermissionDenied: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Нужен доступ к микрофону — разрешите в настройках.'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            onError: (e) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Ошибка записи: $e'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                          ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.theme,
    required this.groupTop,
    required this.groupBottom,
    this.blurUntilTap = false,
    this.onLongPress,
  });

  final MessageModel message;
  final bool isMe;
  final RoomTheme theme;
  final bool blurUntilTap;
  final bool groupTop;
  final bool groupBottom;
  final void Function(Rect rect, Widget bubble)? onLongPress;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  final _bubbleKey = GlobalKey();
  bool _pressed = false;
  bool _imageRevealed = false;

  static const int _snapshotMaxChars = 220;

  void _handleLongPress() {
    final cb = widget.onLongPress;
    if (cb == null) return;
    final ctx = _bubbleKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;
    cb(rect, _buildSnapshotBubble());
  }

  Widget _buildSnapshotBubble() {
    final m = widget.message;
    MessageModel snapMessage = m;
    if (m.text.length > _snapshotMaxChars &&
        !m.isVoice &&
        !m.isImage &&
        !m.isSticker &&
        !m.isVideoNote) {
      final truncated = '${m.text.substring(0, _snapshotMaxChars).trimRight()}…';
      snapMessage = m.copyWithText(truncated);
    }
    return _SnapshotBubble(
      message: snapMessage,
      isMe: widget.isMe,
      theme: widget.theme,
      groupTop: widget.groupTop,
      groupBottom: widget.groupBottom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topRadius = widget.groupTop
        ? Radius.circular(widget.isMe ? 18 : 6)
        : const Radius.circular(18);
    final bottomRadius = widget.groupBottom
        ? Radius.circular(widget.isMe ? 6 : 18)
        : const Radius.circular(18);
    final radius = BorderRadius.only(
      topLeft: widget.isMe ? const Radius.circular(18) : topRadius,
      topRight: widget.isMe ? topRadius : const Radius.circular(18),
      bottomLeft: widget.isMe ? const Radius.circular(18) : bottomRadius,
      bottomRight: widget.isMe ? bottomRadius : const Radius.circular(18),
    );

    final bubbleColor = widget.isMe ? widget.theme.mineBubble : widget.theme.otherBubble;
    final textColor = widget.isMe
        ? (widget.theme.isDark ? Colors.white : Colors.black87)
        : widget.theme.textColor;
    final message = widget.message;
    final isMe = widget.isMe;
    final theme = widget.theme;
    final groupBottom = widget.groupBottom;

    return Padding(
      padding: EdgeInsets.only(bottom: groupBottom ? 2 : 8),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          child: GestureDetector(
            onLongPress: _handleLongPress,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            child: AnimatedScale(
              scale: _pressed ? 0.97 : 1.0,
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              alignment:
                  isMe ? Alignment.centerRight : Alignment.centerLeft,
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    key: _bubbleKey,
                    child: _bubbleContent(
                      bubbleColor: bubbleColor,
                      radius: radius,
                      textColor: textColor,
                    ),
                  ),
              if (!groupBottom)
                Padding(
                  padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormat('HH:mm').format(message.timestamp.toDate()),
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          color: theme.subtleText,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Icon(
                          message.isRead
                              ? Icons.done_all_rounded
                              : Icons.done_rounded,
                          size: 13,
                          color: message.isRead
                              ? AppColors.info
                              : theme.subtleText,
                        ),
                      ],
                    ],
                  ),
                ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubbleContent({
    required Color bubbleColor,
    required BorderRadius radius,
    required Color textColor,
  }) {
    final message = widget.message;
    final theme = widget.theme;
    final isMe = widget.isMe;
    if (message.deleted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor.withOpacity(0.6),
          borderRadius: radius,
          border: Border.all(color: theme.border),
        ),
        child: Text(
          'Сообщение удалено',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontStyle: FontStyle.italic,
            color: theme.subtleText,
          ),
        ),
      );
    }
    if (message.isSticker) {
      return SizedBox(
        width: 128,
        height: 128,
        child: Image.network(
          message.stickerUrl!,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.broken_image_outlined,
            size: 40,
            color: Colors.grey,
          ),
        ),
      );
    }
    if (message.isVideoNote) {
      return VideoNoteBubble(
        url: message.videoNoteUrl!,
        thumbUrl: message.videoNoteThumbUrl,
        durationMs: message.videoNoteDurationMs,
        isMine: isMe,
        size: 140,
      );
    }
    if (message.isImage) {
      final img = Image.network(
        message.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 200,
          height: 200,
          color: theme.otherBubble,
          child: const Icon(Icons.broken_image_outlined,
              size: 40, color: Colors.grey),
        ),
        loadingBuilder: (ctx, child, p) => p == null
            ? child
            : Container(
                width: 200,
                height: 200,
                color: theme.otherBubble,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(strokeWidth: 2),
              ),
      );

      // Фото от незнакомца (не друга) скрыто под размытием, пока не нажмёшь.
      final blurred = widget.blurUntilTap && !_imageRevealed;
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: blurred
            ? GestureDetector(
                onTap: () => setState(() => _imageRevealed = true),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: img,
                    ),
                    Container(
                      width: 200,
                      height: 200,
                      color: Colors.black.withOpacity(0.25),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.visibility_off_rounded,
                            color: Colors.white, size: 28),
                        SizedBox(height: 6),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'Фото от незнакомца.\nНажмите, чтобы открыть',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            : img,
      );
    }
    if (message.isVoice) {
      return VoicePlayerBubble(
        url: message.voiceUrl!,
        durationMs: message.voiceDurationMs ?? 0,
      );
    }
    // Plain text bubble
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: radius,
      ),
      child: Text(
        message.text,
        style: GoogleFonts.inter(
          fontSize: 14,
          color: textColor,
          height: 1.4,
        ),
      ),
    );
  }
}

class _MiniAvatar extends StatelessWidget {
  const _MiniAvatar({
    required this.url,
    required this.name,
    required this.size,
  });

  final String url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: AppColors.brand.withOpacity(0.2),
      backgroundImage: url.isNotEmpty ? NetworkImage(url) : null,
      child: url.isEmpty
          ? Text(
              initials,
              style: TextStyle(
                fontSize: size * 0.4,
                fontWeight: FontWeight.w700,
                color: AppColors.brand,
              ),
            )
          : null,
    );
  }
}

/// Lightweight, non-interactive copy of a [_MessageBubble] used inside the
/// long-press actions overlay. Text is already truncated by the caller, but we
/// also enforce a hard maxHeight so very tall media never fills the screen.
class _SnapshotBubble extends StatelessWidget {
  const _SnapshotBubble({
    required this.message,
    required this.isMe,
    required this.theme,
    required this.groupTop,
    required this.groupBottom,
  });

  final MessageModel message;
  final bool isMe;
  final RoomTheme theme;
  final bool groupTop;
  final bool groupBottom;

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.42;
    // Видео-кружок в оверлее показываем статичной круглой превью (без live-
    // плеера). Иначе на вебе всплывает родное меню браузера, а сам кружок
    // расползается в овал.
    if (message.isVideoNote) {
      return _StaticVideoNoteSnapshot(
        thumbUrl: message.videoNoteThumbUrl,
        isMe: isMe,
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: ClipRect(
        child: _MessageBubble(
          message: message,
          isMe: isMe,
          theme: theme,
          groupTop: groupTop,
          groupBottom: groupBottom,
        ),
      ),
    );
  }
}

/// Статичный круглый снимок видео-кружка для оверлея действий: квадрат 140×140
/// → ровный круг, без HTML-видео. Соотношение сторон фиксировано, овал
/// исключён.
class _StaticVideoNoteSnapshot extends StatelessWidget {
  const _StaticVideoNoteSnapshot({
    required this.thumbUrl,
    required this.isMe,
  });

  final String? thumbUrl;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    const double size = 140;
    final ring = isMe ? Colors.white : Theme.of(context).colorScheme.primary;
    final hasThumb = thumbUrl != null && thumbUrl!.isNotEmpty;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ring.withOpacity(0.45), width: 3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: ClipOval(
              child: SizedBox.expand(
                child: ColoredBox(
                  color: Colors.black,
                  child: hasThumb
                      ? Image.network(
                          thumbUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.45),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.play_arrow_rounded,
                color: Colors.white, size: 26),
          ),
        ],
      ),
    );
  }
}

class _MessageEntry extends StatelessWidget {
  const _MessageEntry({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
            