
import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/utils/spam_guard.dart';
import 'package:dating_app/pages/rooms/room_members_page.dart';
import 'package:dating_app/services/room_service.dart';
import 'package:dating_app/services/video_note_service.dart';
import 'package:dating_app/services/voice_message_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/theme/room_themes.dart';
import 'package:dating_app/utils/storage_error.dart';
import 'package:dating_app/widgets/message_actions_overlay.dart';
import 'package:dating_app/widgets/sticker_picker_sheet.dart';
import 'package:dating_app/widgets/video_note_bubble.dart';
import 'package:dating_app/widgets/hold_to_record_video_button.dart';
import 'package:dating_app/widgets/voice_player_bubble.dart';
import 'package:dating_app/widgets/voice_recorder_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class RoomChatPage extends StatefulWidget {
  const RoomChatPage({super.key, required this.roomId, required this.me});

  final String roomId;
  final UserModel me;

  @override
  State<RoomChatPage> createState() => _RoomChatPageState();
}

class _RoomChatPageState extends State<RoomChatPage> {
  final _rooms = RoomService();
  final _voice = VoiceMessageService();
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _spamGuard = SpamGuard();
  bool _uploadingVoice = false;
  bool _uploadingVideoNote = false;
  bool _hasText = false;
  bool _kicked = false;

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(() {
      final has = _textCtrl.text.trim().isNotEmpty;
      if (has != _hasText && mounted) setState(() => _hasText = has);
    });
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    _voice.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    final spam = _spamGuard.check(text);
    if (spam != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(spam), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    _textCtrl.clear();
    await _rooms.sendMessage(
      roomId: widget.roomId,
      authorId: widget.me.uid,
      authorName: widget.me.name ?? '',
      authorVerified: widget.me.hasVerificationBadge,
      text: text,
    );
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _pickAndSendSticker() async {
    final url = await showStickerPicker(context);
    if (url == null || !mounted) return;
    try {
      await _rooms.sendSticker(
        roomId: widget.roomId,
        authorId: widget.me.uid,
        authorName: widget.me.name ?? '',
        authorVerified: widget.me.hasVerificationBadge,
        stickerUrl: url,
      );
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

  Future<void> _sendVoice(String path, Duration duration) async {
    if (_uploadingVoice) return;
    setState(() => _uploadingVoice = true);
    try {
      final up = await _voice.upload(
        localPath: path,
        duration: duration,
        roomId: widget.roomId,
      );
      await _rooms.sendVoiceMessage(
        roomId: widget.roomId,
        authorId: widget.me.uid,
        authorName: widget.me.name ?? '',
        authorVerified: widget.me.hasVerificationBadge,
        voiceUrl: up.url,
        durationMs: up.duration.inMilliseconds,
      );
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 220),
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

  void _showVideoNoteVerifyRequired() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Чтобы отправлять видео-кружки, нужна верификация. '
          'Открой профиль → «Верификация».',
        ),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _uploadAndSendVideoNote(VideoNoteRecordingResult result) async {
    if (_uploadingVideoNote || !mounted) return;
    setState(() => _uploadingVideoNote = true);
    try {
      final uploader = VideoNoteService();
      final up = await uploader.upload(
        localPath: result.filePath,
        duration: result.duration,
        roomId: widget.roomId,
        xfile: result.xfile,
      );
      await _rooms.sendVideoNote(
        roomId: widget.roomId,
        authorId: widget.me.uid,
        authorName: widget.me.name ?? '',
        authorVerified: widget.me.hasVerificationBadge,
        videoUrl: up.url,
        durationMs: up.duration.inMilliseconds,
      );
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 220),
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

  Future<void> _leave() async {
    await _rooms.leave(widget.roomId,
        userId: widget.me.uid, userName: widget.me.name ?? '');
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _toggleClosed(RoomModel room) async {
    final closing = !room.isClosed;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(closing ? 'Закрыть комнату?' : 'Открыть комнату?'),
        content: Text(
          closing
              ? 'Новые участники не смогут найти и войти в комнату. '
                'Те, кто уже внутри, останутся.'
              : 'Комната снова появится в общем списке и будет доступна всем.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(closing ? 'Закрыть' : 'Открыть'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (closing) {
        await _rooms.closeRoom(widget.roomId, userId: widget.me.uid);
      } else {
        await _rooms.reopenRoom(widget.roomId, userId: widget.me.uid);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось: $e'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  void _openMembers(RoomModel room) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RoomMembersPage(room: room, me: widget.me),
      ),
    );
  }

  Future<void> _openThemePicker(RoomTheme current) async {
    final chosen = await showModalBottomSheet<RoomTheme>(
      context: context,
      backgroundColor: current.surfaceCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ThemePickerSheet(current: current),
    );
    if (chosen == null || chosen.id == current.id) return;
    try {
      await _rooms.changeTheme(
        roomId: widget.roomId,
        themeId: chosen.id,
        themeLabel: chosen.label,
        userName: widget.me.name ?? '',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось сменить тему: $e'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<RoomModel>(
      stream: _rooms.watchRoom(widget.roomId),
      builder: (context, snap) {
        final room = snap.data;
        final theme = roomThemeById(room?.theme);

        if (snap.hasData &&
            room != null &&
            !room.participants.contains(widget.me.uid) &&
            !_kicked) {
          _kicked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final route = ModalRoute.of(context);
            if (route != null && route.isCurrent) {
              Navigator.of(context).pop();
            }
          });
        }
        if (snap.connectionState == ConnectionState.active &&
            room == null &&
            !_kicked) {
          _kicked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final route = ModalRoute.of(context);
            if (route != null && route.isCurrent) {
              Navigator.of(context).pop();
            }
          });
        }

        return Scaffold(
          backgroundColor: theme.background,
          appBar: _buildAppBar(room, theme),
          body: SafeArea(
            child: Column(
              children: [
                if (room != null && room.isClosed)
                  _ClosedBanner(theme: theme),
                Expanded(child: _buildMessages(theme, room)),
                _buildComposer(theme, room),
              ],
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(RoomModel? room, RoomTheme theme) {
    return AppBar(
      backgroundColor: theme.appBarBg,
      surfaceTintColor: theme.appBarBg,
      foregroundColor: theme.textColor,
      elevation: 0,
      iconTheme: IconThemeData(color: theme.textColor),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: theme.border),
      ),
      title: room == null
          ? Text('Комната', style: TextStyle(color: theme.textColor))
          : Row(
              children: [
                _CategoryBadge(
                  emoji: roomCategoryById(room.category).emoji,
                  bg: theme.surfaceCard,
                  borderColor: theme.border,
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
                              room.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: theme.textColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (room.isPrivate) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.vpn_key_rounded,
                                size: 13,
                                color: theme.subtleText),
                          ],
                          if (room.isClosed) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.lock_rounded,
                                size: 13,
                                color: theme.subtleText),
                          ],
                          if (room.verifiedOnly) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.verified_rounded,
                                size: 14, color: AppColors.success),
                          ],
                        ],
                      ),
                      Text(
                        '${room.occupancy}/${room.maxParticipants}'
                        '${room.isPrivate ? ' · Приватная' : ''}'
                        '${room.isClosed ? ' · Закрыта' : ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.subtleText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        IconButton(
          tooltip: 'Участники',
          icon: Icon(Icons.group_outlined, color: theme.textColor),
          onPressed: room == null ? null : () => _openMembers(room),
        ),
        IconButton(
          tooltip: 'Сменить тему',
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.palette_outlined, color: theme.textColor),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: theme.swatch,
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.appBarBg, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          onPressed: () => _openThemePicker(theme),
        ),
        
        if (room != null && room.createdBy == widget.me.uid)
          IconButton(
            tooltip: room.isClosed ? 'Открыть комнату' : 'Закрыть комнату',
            icon: Icon(
              room.isClosed
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
              color: room.isClosed ? AppColors.success : theme.textColor,
            ),
            onPressed: () => _toggleClosed(room),
          ),
        if (room != null && room.createdBy == widget.me.uid)
          IconButton(
            tooltip: 'Пароль комнаты',
            icon: Icon(
              room.isPrivate
                  ? Icons.vpn_key_rounded
                  : Icons.vpn_key_outlined,
              color: room.isPrivate ? AppColors.brand : theme.textColor,
            ),
            onPressed: () => _managePassword(room),
          ),
        IconButton(
          tooltip: 'Выйти из комнаты',
          icon: Icon(Icons.logout_rounded, color: theme.textColor),
          onPressed: _leave,
        ),
      ],
    );
  }

  /// Создатель управляет паролем комнаты: задать/сменить или убрать (сделать
  /// открытой). Показывается из кнопки-ключа в шапке.
  Future<void> _managePassword(RoomModel room) async {
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 18,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.vpn_key_rounded, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    room.isPrivate ? 'Пароль комнаты' : 'Сделать приватной',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                room.isPrivate
                    ? 'Задайте новый пароль или сделайте комнату открытой.'
                    : 'Введите пароль — войти смогут только те, кто его знает.',
                style: TextStyle(
                    fontSize: 13, color: scheme.onSurface.withOpacity(0.6)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: 'Новый пароль (от 4 символов)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    final pw = ctrl.text.trim();
                    if (pw.length < 4) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                            content: Text('Пароль от 4 символов')),
                      );
                      return;
                    }
                    Navigator.pop(ctx);
                    _applySetPassword(pw);
                  },
                  child: Text(
                      room.isPrivate ? 'Сменить пароль' : 'Сделать приватной'),
                ),
              ),
              if (room.isPrivate) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _applyRemovePassword();
                    },
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: const Text('Сделать открытой (убрать пароль)'),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
    ctrl.dispose();
  }

  Future<void> _applySetPassword(String pw) async {
    try {
      await _rooms.setRoomPassword(
        roomId: widget.roomId,
        userId: widget.me.uid,
        password: pw,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Пароль обновлён. Комната приватная.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _applyRemovePassword() async {
    try {
      await _rooms.removeRoomPassword(
        roomId: widget.roomId,
        userId: widget.me.uid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Комната снова открытая.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _confirmDeleteRoomMessage(String messageId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить сообщение?'),
        content: const Text('Сообщение исчезнет у всех в комнате.'),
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
      await _rooms.deleteMessage(
        roomId: widget.roomId,
        messageId: messageId,
        currentUserId: widget.me.uid,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить: $e')),
      );
    }
  }

  void _showRoomMessageActions({
    required Rect rect,
    required Widget bubble,
    required RoomMessage message,
    required bool isMine,
    required bool canDelete,
  }) {
    final actions = <MessageAction>[];

    if (!message.isVoice && !message.isVideoNote && !message.isSticker &&
        message.text.isNotEmpty) {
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

    if (canDelete) {
      actions.add(MessageAction(
        icon: Icons.delete_outline_rounded,
        label: 'Удалить',
        destructive: true,
        onTap: () => _confirmDeleteRoomMessage(message.id),
      ));
    }

    if (!isMine) {
      actions.add(MessageAction(
        icon: Icons.flag_outlined,
        label: 'Пожаловаться',
        destructive: true,
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Жалоба отправлена модератору'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ));
    }

    if (actions.isEmpty) return;

    MessageActionsOverlay.show(
      context: context,
      originRect: rect,
      bubble: bubble,
      actions: actions,
      isMe: isMine,
    );
  }

  Widget _buildMessages(RoomTheme theme, RoomModel? room) {
    final isCreator = room?.createdBy == widget.me.uid;
    return StreamBuilder<List<RoomMessage>>(
      stream: _rooms.watchMessages(widget.roomId),
      builder: (context, snap) {
        final messages =
            (snap.data ?? []).where((m) => !m.deleted).toList();
        if (messages.isEmpty) {
          return Center(
            child: Text(
              'Напишите первое сообщение',
              style: TextStyle(
                color: theme.subtleText,
                fontSize: 13,
              ),
            ),
          );
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollCtrl.hasClients) {
            _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
          }
        });

        return ListView.builder(
          controller: _scrollCtrl,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          itemCount: messages.length,
          itemBuilder: (_, i) {
            final m = messages[i];
            final prev = i > 0 ? messages[i - 1] : null;

            final showDate = prev == null ||
                !_sameDay(prev.sentAt, m.sentAt);

            final groupedWithPrev = prev != null &&
                !prev.isSystem &&
                !m.isSystem &&
                prev.authorId == m.authorId &&
                m.sentAt.difference(prev.sentAt).inMinutes.abs() < 3;

            final widgets = <Widget>[];
            if (showDate) {
              widgets.add(_DateDivider(date: m.sentAt, theme: theme));
            }
            if (m.isSystem) {
              widgets.add(_SystemBubble(text: m.text, theme: theme));
            } else {
              final isMine = m.authorId == widget.me.uid;
              final canDelete = !m.deleted && (isMine || isCreator);
              widgets.add(_MessageBubble(
                message: m,
                isMine: isMine,
                theme: theme,
                showAuthor: !isMine && !groupedWithPrev,
                showAvatar: !isMine && !groupedWithPrev,
                onLongPress: (rect, bubble) => _showRoomMessageActions(
                  rect: rect,
                  bubble: bubble,
                  message: m,
                  isMine: isMine,
                  canDelete: canDelete,
                ),
              ));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widgets,
            );
          },
        );
      },
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _buildComposer(RoomTheme theme, RoomModel? room) {
    if (room != null && !room.participants.contains(widget.me.uid)) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        decoration: BoxDecoration(
          color: theme.composerBg,
          border: Border(top: BorderSide(color: theme.border)),
        ),
        alignment: Alignment.center,
        child: Text(
          'Вас удалили из комнаты — писать нельзя',
          style: TextStyle(
            fontSize: 13,
            color: theme.subtleText,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    final inputBg = theme.isDark ? theme.surfaceCard : Colors.white;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: theme.composerBg,
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            tooltip: 'Стикеры',
            onPressed: _pickAndSendSticker,
            icon: Icon(Icons.emoji_emotions_outlined, color: theme.subtleText),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: _uploadingVideoNote
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: Padding(
                      padding: EdgeInsets.all(3),
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                  )
                : HoldToRecordVideoButton(
                    canRecord: widget.me.hasVerificationBadge &&
                        !_uploadingVideoNote,
                    iconColor: theme.subtleText,
                    onBlockedTap: _showVideoNoteVerifyRequired,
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
              controller: _textCtrl,
              maxLines: 5,
              minLines: 1,
              textInputAction: TextInputAction.send,
              textAlignVertical: TextAlignVertical.center,
              onSubmitted: (_) => _send(),
              style: TextStyle(color: theme.textColor, fontSize: 14),
              cursorColor: theme.textColor,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Сообщение',
                hintStyle:
                    TextStyle(color: theme.subtleText, fontSize: 14),
                filled: true,
                fillColor: inputBg,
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
                      BorderSide(color: theme.textColor.withOpacity(0.35)),
                ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
              ),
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
          else if (_hasText)
            Material(
              color: theme.isDark ? Colors.white : AppColors.textPrimary,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: _send,
                customBorder: const CircleBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    Icons.send_rounded,
                    color: theme.isDark
                        ? AppColors.textPrimary
                        : Colors.white,
                    size: 20,
                  ),
                ),
              ),
            )
          else
            VoiceRecorderButton(
              color: theme.isDark ? Colors.white : AppColors.textPrimary,
              iconColor:
                  theme.isDark ? AppColors.textPrimary : Colors.white,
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
        ],
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge({
    required this.emoji,
    required this.bg,
    required this.borderColor,
  });

  final String emoji;
  final Color bg;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor),
      ),
      child: Text(emoji, style: const TextStyle(fontSize: 17)),
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.date, required this.theme});
  final DateTime date;
  final RoomTheme theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: theme.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              _formatDate(date),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.subtleText,
                letterSpacing: 0.2,
              ),
            ),
          ),
          Expanded(child: Container(height: 1, color: theme.border)),
        ],
      ),
    );
  }

  static String _formatDate(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Вчера';
    const months = [
      'янв', 'фев', 'мар', 'апр', 'мая', 'июн',
      'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'
    ];
    final label = '${d.day} ${months[d.month - 1]}';
    if (d.year != now.year) return '$label ${d.year}';
    return label;
  }
}

class _SystemBubble extends StatelessWidget {
  const _SystemBubble({required this.text, required this.theme});
  final String text;
  final RoomTheme theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: theme.systemBubble,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: theme.border),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: theme.subtleText,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.theme,
    required this.showAuthor,
    required this.showAvatar,
    this.onLongPress,
  });

  final RoomMessage message;
  final bool isMine;
  final RoomTheme theme;
  final bool showAuthor;
  final bool showAvatar;
  final void Function(Rect rect, Widget bubble)? onLongPress;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  final _bubbleKey = GlobalKey();
  bool _pressed = false;

  RoomMessage get message => widget.message;
  bool get isMine => widget.isMine;
  RoomTheme get theme => widget.theme;
  bool get showAuthor => widget.showAuthor;
  bool get showAvatar => widget.showAvatar;

  void _handleLongPress() {
    final cb = widget.onLongPress;
    if (cb == null) return;
    final ctx = _bubbleKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;
    cb(rect, _snapshot());
  }

  Widget _snapshot() {
    return _MessageBubble(
      message: widget.message,
      isMine: widget.isMine,
      theme: widget.theme,
      showAuthor: widget.showAuthor,
      showAvatar: widget.showAvatar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = isMine ? theme.mineBubble : theme.otherBubble;

    final fg = theme.textColor;

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMine ? 16 : 6),
      bottomRight: Radius.circular(isMine ? 6 : 16),
    );

    if (message.isSticker) {
      final bubble = SizedBox(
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
      return Padding(
        padding: EdgeInsets.only(
          top: showAuthor ? 8 : 2,
          bottom: 2,
          left: isMine ? 40 : 0,
          right: isMine ? 0 : 40,
        ),
        child: Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: _wrapLongPress(bubble),
        ),
      );
    }

    if (message.isVideoNote) {
      final bubble = VideoNoteBubble(
        url: message.videoNoteUrl!,
        thumbUrl: message.videoNoteThumbUrl,
        durationMs: message.videoNoteDurationMs,
        isMine: isMine,
        size: 140,
      );
      return Padding(
        padding: EdgeInsets.only(
          top: showAuthor ? 8 : 2,
          bottom: 2,
          left: isMine ? 40 : 0,
          right: isMine ? 0 : 40,
        ),
        child: Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: _wrapLongPress(bubble),
        ),
      );
    }

    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: theme.border),
        boxShadow: theme.isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.isVoice)
            VoicePlayerBubble(
              url: message.voiceUrl!,
              durationMs: message.voiceDurationMs ?? 0,
              foreground: fg,
              accent: theme.isDark ? AppColors.brand : AppColors.textPrimary,
            )
          else
            Text(
              message.text,
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                height: 1.35,
              ),
            ),
          const SizedBox(height: 3),
          Text(
            _formatTime(message.sentAt),
            style: TextStyle(
              fontSize: 10,
              color: fg.withOpacity(0.55),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(
        top: showAuthor ? 8 : 2,
        bottom: 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMine) _avatar(),
          if (!isMine) const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (showAuthor && !isMine)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            message.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: theme.subtleText,
                            ),
                          ),
                        ),
                        if (message.authorVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded,
                              size: 11, color: AppColors.success),
                        ],
                      ],
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.72,
                  ),
                  child: _wrapLongPress(bubble),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wrapLongPress(Widget child) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: widget.onLongPress == null ? null : _handleLongPress,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(key: _bubbleKey, child: child),
      ),
    );
  }

  Widget _avatar() {
    if (!showAvatar) {
      return const SizedBox(width: 28);
    }
    final letter = message.authorName.trim().isNotEmpty
        ? message.authorName.trim().substring(0, 1).toUpperCase()
        : '?';
    final color = _avatarColor(message.authorName);
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }

  static Color _avatarColor(String name) {
    const palette = [
      Color(0xFFE07A8B),
      Color(0xFFE4A24A),
      Color(0xFF7FB685),
      Color(0xFF5EA8D6),
      Color(0xFF9A7BC1),
      Color(0xFFD98C70),
      Color(0xFF4FB8A4),
      Color(0xFFC06D98),
    ];
    if (name.isEmpty) return palette.first;
    var hash = 0;
    for (final c in name.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  static String _formatTime(DateTime d) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _ThemePickerSheet extends StatelessWidget {
  const _ThemePickerSheet({required this.current});
  final RoomTheme current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: current.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Тема комнаты',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: current.textColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Её увидят все участники',
              style: TextStyle(
                fontSize: 12.5,
                color: current.subtleText,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final t in roomThemes)
                  _ThemeTile(
                    theme: t,
                    selected: t.id == current.id,
                    titleColor: current.textColor,
                    onTap: () => Navigator.pop(context, t),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.theme,
    required this.selected,
    required this.titleColor,
    required this.onTap,
  });

  final RoomTheme theme;
  final bool selected;
  final Color titleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? titleColor : titleColor.withOpacity(0.15),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: theme.swatch,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(theme.emoji,
                    style: const TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              theme.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight:
                    selected ? FontWeight.w600 : FontWeight.w400,
                color: titleColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClosedBanner extends StatelessWidget {
  const _ClosedBanner({required this.theme});
  final RoomTheme theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: theme.systemBubble,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_rounded, size: 13, color: theme.subtleText),
          const SizedBox(width: 6),
          Text(
            'Комната закрыта — новые участники не могут войти',
            style: TextStyle(
              fontSize: 12,
              color: theme.subtleText,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
