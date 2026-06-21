import 'package:dating_app/models/avatar_frame.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/subscription/paywall_page.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/widgets/avatar_frame_view.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const Color _kPro = Color(0xFFFFC042);
const Color _kPlus = Color(0xFF8E7BFF);

/// Экран кастомизации рамки аватара-«кружка».
///
/// PLUS открывает цветные рамки, PRO — анимированные (огонь, сердцебиение и
/// т.д.). Закрытые рамки ведут на экран подписки. Выбор сохраняется в поле
/// `avatarFrame` пользователя и при возврате передаётся через `Navigator.pop`.
class AvatarFramePage extends StatefulWidget {
  const AvatarFramePage({super.key, required this.user});

  final UserModel user;

  @override
  State<AvatarFramePage> createState() => _AvatarFramePageState();
}

class _AvatarFramePageState extends State<AvatarFramePage> {
  final FirestoreService _service = FirestoreService();

  late UserModel _user;
  late AvatarFrame _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _selected = AvatarFrame.byId(_user.avatarFrame);
  }

  bool _unlocked(AvatarFrame f) => _user.activeTier.atLeast(f.minTier);

  Future<void> _onTapFrame(AvatarFrame f) async {
    if (_unlocked(f)) {
      setState(() => _selected = f);
      return;
    }
    // Закрытая рамка — ведём на подписку нужного уровня.
    final upgraded = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PaywallPage(highlight: f.minTier)),
    );
    if (upgraded == true) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final fresh = await _service.getUserProfile(uid);
        if (fresh != null && mounted) {
          setState(() {
            _user = fresh;
            if (_unlocked(f)) _selected = f;
          });
        }
      }
    }
  }

  Future<void> _save() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      await _service.updateAvatarFrame(uid, _selected.id);
      if (!mounted) return;
      Navigator.of(context).pop(_selected.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить. Попробуйте ещё раз.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final changed = _selected.id != _user.avatarFrame;
    final photo = _user.mainPhoto;
    final initial = _user.name;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Рамка аватара'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _Preview(
                  frameId: _selected.id,
                  imageUrl: photo,
                  initial: initial,
                  label: _selected.label,
                  minTier: _selected.minTier,
                ),
                const SizedBox(height: 18),
                _TierHint(tier: _user.activeTier),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: AvatarFrame.catalog.length,
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    // Запас по высоте, чтобы аватар + название + бейдж не
                    // переполняли ячейку даже на узких экранах (320 px).
                    childAspectRatio: 0.72,
                  ),
                  itemBuilder: (context, i) {
                    final f = AvatarFrame.catalog[i];
                    return _FrameTile(
                      frame: f,
                      selected: f.id == _selected.id,
                      locked: !_unlocked(f),
                      imageUrl: photo,
                      initial: initial,
                      onTap: () => _onTapFrame(f),
                    );
                  },
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: (!changed || _saving) ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        scheme.onSurface.withOpacity(0.12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: Colors.white),
                        )
                      : Text(
                          changed ? 'Сохранить' : 'Сохранено',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.frameId,
    required this.imageUrl,
    required this.initial,
    required this.label,
    required this.minTier,
  });

  final String frameId;
  final String? imageUrl;
  final String? initial;
  final String label;
  final SubscriptionTier minTier;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 26),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(0.35),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          AvatarFrameView(
            frameId: frameId,
            size: 148,
            imageUrl: imageUrl,
            initial: initial,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              if (minTier != SubscriptionTier.free) ...[
                const SizedBox(width: 8),
                _TierChip(tier: minTier),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TierHint extends StatelessWidget {
  const _TierHint({required this.tier});
  final SubscriptionTier tier;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final String text;
    switch (tier) {
      case SubscriptionTier.pro:
        text = 'У вас Pro — доступны все рамки, включая анимированные.';
        break;
      case SubscriptionTier.plus:
        text = 'У вас Plus — доступны цветные рамки. Анимированные открывает Pro.';
        break;
      case SubscriptionTier.free:
        text = 'Цветные рамки открывает Plus, анимированные — Pro.';
        break;
    }
    return Row(
      children: [
        Icon(Icons.info_outline_rounded,
            size: 17, color: scheme.onSurface.withOpacity(0.5)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: scheme.onSurface.withOpacity(0.6),
            ),
          ),
        ),
      ],
    );
  }
}

class _FrameTile extends StatelessWidget {
  const _FrameTile({
    required this.frame,
    required this.selected,
    required this.locked,
    required this.imageUrl,
    required this.initial,
    required this.onTap,
  });

  final AvatarFrame frame;
  final bool selected;
  final bool locked;
  final String? imageUrl;
  final String? initial;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withOpacity(0.10)
              : scheme.surfaceVariant.withOpacity(0.30),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: locked ? 0.55 : 1,
                  // В сетке рамки статичны (без анимации) — плавность и заряд
                  // батареи. Анимация играет в большом превью сверху.
                  child: AvatarFrameView(
                    frameId: frame.id,
                    size: 56,
                    imageUrl: imageUrl,
                    initial: initial,
                    animate: false,
                  ),
                ),
                if (locked)
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_rounded,
                        size: 14, color: Colors.white),
                  ),
                if (selected && !locked)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 13, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                frame.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface.withOpacity(0.8),
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (frame.minTier != SubscriptionTier.free)
              _TierChip(tier: frame.minTier, small: true)
            else
              const SizedBox(height: 15),
          ],
        ),
      ),
    );
  }
}

class _TierChip extends StatelessWidget {
  const _TierChip({required this.tier, this.small = false});
  final SubscriptionTier tier;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final isPro = tier == SubscriptionTier.pro;
    final color = isPro ? _kPro : _kPlus;
    final label = isPro ? 'PRO' : 'PLUS';
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: small ? 6 : 8, vertical: small ? 1.5 : 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(small ? 5 : 7),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: small ? 8.5 : 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
