
import 'package:dating_app/models/room_model.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/rooms/room_chat_page.dart';
import 'package:dating_app/services/room_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class CreateRoomPage extends StatefulWidget {
  const CreateRoomPage({super.key, required this.me});
  final UserModel me;

  @override
  State<CreateRoomPage> createState() => _CreateRoomPageState();
}

class _CreateRoomPageState extends State<CreateRoomPage> {
  final _rooms = RoomService();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  String _category = 'talk';
  int _maxParticipants = 8;
  RoomGenderFilter _gender = RoomGenderFilter.any;
  bool _verifiedOnly = false;
  bool _sending = false;
  RoomJoinMode _joinMode = RoomJoinMode.open;
  bool _isPrivate = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      _toast('Придумайте название комнаты');
      return;
    }
    if (_verifiedOnly && !widget.me.hasVerificationBadge) {
      _toast('Фильтр «только верифицированные» доступен верифицированным.');
      return;
    }
    if (_isPrivate && _passwordCtrl.text.trim().length < 4) {
      _toast('Для приватной комнаты задайте пароль (от 4 символов).');
      return;
    }
    setState(() => _sending = true);
    try {
      final id = await _rooms.createRoom(
        title: title,
        category: _category,
        description: _descCtrl.text,
        createdBy: widget.me.uid,
        createdByName: widget.me.name ?? '',
        createdByVerified: widget.me.hasVerificationBadge,
        maxParticipants: _maxParticipants,
        genderFilter: _gender,
        verifiedOnly: _verifiedOnly,
        joinMode: _joinMode,
        isPrivate: _isPrivate,
        password: _isPrivate ? _passwordCtrl.text : null,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => RoomChatPage(roomId: id, me: widget.me),
        ),
      );
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _toast(String msg) {
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: TextStyle(color: scheme.surface)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.onSurface,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Новая комната'),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: dividerColor),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          _label('Название'),
          const SizedBox(height: 6),
          TextField(
            controller: _titleCtrl,
            maxLength: 48,
            decoration: _inputDecoration(
                hint: 'Например, Играем в бункер 21+'),
          ),
          const SizedBox(height: 12),
          _label('Категория'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: roomCategories.map((c) {
              final active = _category == c.id;
              return _selectChip(
                label: '${c.emoji} ${c.label}',
                selected: active,
                onTap: () => setState(() => _category = c.id),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          _label('Описание (необязательно)'),
          const SizedBox(height: 6),
          TextField(
            controller: _descCtrl,
            maxLength: 180,
            maxLines: 3,
            decoration: _inputDecoration(
                hint: 'Например: ищем четвёртого, играем до полуночи.'),
          ),
          const SizedBox(height: 12),
          _label('Максимум участников'),
          const SizedBox(height: 8),
          Slider(
            value: _maxParticipants.toDouble(),
            onChanged: (v) => setState(() => _maxParticipants = v.round()),
            min: 2,
            max: 16,
            divisions: 14,
            label: '$_maxParticipants',
            activeColor: scheme.onSurface,
            inactiveColor: dividerColor,
          ),
          Center(
            child: Text(
              '$_maxParticipants человек',
              style: TextStyle(
                fontSize: 13,
                color: secondary,
              ),
            ),
          ),
          const SizedBox(height: 18),
          _label('Кого приглашаем'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _selectChip(
                  label: 'Все',
                  selected: _gender == RoomGenderFilter.any,
                  onTap: () =>
                      setState(() => _gender = RoomGenderFilter.any),
                  expanded: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _selectChip(
                  label: 'Только девушки',
                  selected: _gender == RoomGenderFilter.female,
                  onTap: () =>
                      setState(() => _gender = RoomGenderFilter.female),
                  expanded: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _selectChip(
                  label: 'Только парни',
                  selected: _gender == RoomGenderFilter.male,
                  onTap: () =>
                      setState(() => _gender = RoomGenderFilter.male),
                  expanded: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _label('Вступление'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _selectChip(
                  label: 'Свободное',
                  selected: _joinMode == RoomJoinMode.open,
                  onTap: () =>
                      setState(() => _joinMode = RoomJoinMode.open),
                  expanded: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _selectChip(
                  label: 'По согласию',
                  selected: _joinMode == RoomJoinMode.approval,
                  onTap: () =>
                      setState(() => _joinMode = RoomJoinMode.approval),
                  expanded: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _joinMode == RoomJoinMode.open
                ? 'Любой может войти в комнату сразу.'
                : 'Новые участники отправляют заявку, вы её одобряете.',
            style: TextStyle(
              fontSize: 12,
              color: secondary,
            ),
          ),
          const SizedBox(height: 18),
          _label('Тип комнаты'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _selectChip(
                  label: '🌐 Открытая',
                  selected: !_isPrivate,
                  onTap: () => setState(() => _isPrivate = false),
                  expanded: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _selectChip(
                  label: '🔒 Приватная',
                  selected: _isPrivate,
                  onTap: () => setState(() => _isPrivate = true),
                  expanded: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _isPrivate
                ? 'Войти можно только по паролю — его задаёте вы.'
                : 'Комната видна всем и открыта для входа.',
            style: TextStyle(fontSize: 12, color: secondary),
          ),
          if (_isPrivate) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _passwordCtrl,
              obscureText: true,
              maxLength: 32,
              decoration:
                  _inputDecoration(hint: 'Пароль комнаты (от 4 символов)'),
            ),
          ],
          const SizedBox(height: 18),
          _verifiedOnlySwitch(),
          const SizedBox(height: 28),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _sending ? null : _create,
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _sending
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: scheme.onPrimary,
                      ),
                    )
                  : const Text(
                      'Создать комнату',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint}) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final muted = scheme.onSurface.withOpacity(0.45);
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: muted, fontSize: 14),
      filled: true,
      fillColor: scheme.surface,
      counterText: '',
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: dividerColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: dividerColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.2),
      ),
    );
  }

  Widget _selectChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool expanded = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final child = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      alignment: expanded ? Alignment.center : null,
      decoration: BoxDecoration(
        color: selected ? scheme.onSurface : scheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: selected ? scheme.onSurface : dividerColor,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: selected ? scheme.surface : scheme.onSurface,
        ),
      ),
    );
    return GestureDetector(onTap: onTap, child: child);
  }

  Widget _verifiedOnlySwitch() {
    final scheme = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor;
    final secondary = scheme.onSurface.withOpacity(0.65);
    final canToggle = widget.me.hasVerificationBadge;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dividerColor),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded,
              size: 18, color: AppColors.success),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Только верифицированные',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  canToggle
                      ? 'Войти смогут только подтверждённые пользователи.'
                      : 'Доступно только верифицированным.',
                  style: TextStyle(
                    fontSize: 12,
                    color: secondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _verifiedOnly,
            onChanged: canToggle
                ? (v) => setState(() => _verifiedOnly = v)
                : null,
            activeColor: AppColors.success,
          ),
        ],
      ),
    );
  }
}
