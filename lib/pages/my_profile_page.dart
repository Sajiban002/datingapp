
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/models/album_layout.dart';
import 'package:dating_app/models/avatar_frame.dart';
import 'package:dating_app/models/subscription.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/avatar_frame_page.dart';
import 'package:dating_app/widgets/avatar_frame_view.dart';
import 'package:dating_app/widgets/album_grid.dart';
import 'package:dating_app/widgets/album_grid_editor.dart';
import 'package:dating_app/pages/music/album_picker_page.dart';
import 'package:dating_app/pages/subscription/paywall_page.dart';
import 'package:dating_app/pages/blocked_users_page.dart';
import 'package:dating_app/pages/notification_settings_page.dart';
import 'package:dating_app/pages/friends_search_page.dart';
import 'package:dating_app/pages/verification_page.dart';
import 'package:dating_app/services/auth_service.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:dating_app/services/account_service.dart';
import 'package:dating_app/services/dnd_service.dart';
import 'package:dating_app/services/image_moderation_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/utils/gif_utils.dart';
import 'package:dating_app/utils/media_limits.dart';
import 'package:dating_app/services/image_picker_service.dart';
import 'package:dating_app/widgets/image_rejected_dialog.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/services/subscription_service.dart';
import 'package:dating_app/services/username_service.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/theme/theme_controller.dart';
import 'package:dating_app/widgets/image_cropper_page.dart';
import 'package:dating_app/widgets/privacy_settings_section.dart';
import 'package:dating_app/widgets/profile_card_tab.dart';
import 'package:dating_app/services/privacy_service.dart';
import 'package:dating_app/widgets/sun_moon_toggle.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class MyProfilePage extends StatefulWidget {
  const MyProfilePage({Key? key}) : super(key: key);

  @override
  State<MyProfilePage> createState() => _MyProfilePageState();
}

class _MyProfilePageState extends State<MyProfilePage> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final StorageService _storageService = StorageService();
  final ImagePickerService _imagePickerService = ImagePickerService();
  final User? currentUser = FirebaseAuth.instance.currentUser;

  Stream<UserModel>? _profileStream;

  bool _isUpdatingAvatar = false;
  bool _isAddingPhoto = false;
  bool _isUploadingBanner = false;
  bool _isUpdatingCard = false;

  @override
  void initState() {
    super.initState();
    final uid = currentUser?.uid;
    if (uid != null) {
      _profileStream = _firestoreService.getUserProfileStream(uid);
    }
  }

  /// Проверяет право [test] у текущего пользователя. Если права нет —
  /// открывает экран подписки и, после возможной покупки, перепроверяет.
  /// Возвращает true, если право в итоге есть.
  Future<bool> _ensureEntitled(
    bool Function(Entitlements) test, {
    SubscriptionTier highlight = SubscriptionTier.pro,
  }) async {
    final uid = currentUser?.uid;
    if (uid == null) return false;
    final me = await _firestoreService.getUserProfile(uid);
    if (me != null && test(me.entitlements)) return true;
    if (!mounted) return false;
    final upgraded = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PaywallPage(highlight: highlight)),
    );
    if (upgraded == true) {
      final refreshed = await _firestoreService.getUserProfile(uid);
      return refreshed != null && test(refreshed.entitlements);
    }
    return false;
  }

  /// Проверка изображения через Cloud Vision SafeSearch перед загрузкой.
  /// Возвращает true, если можно загружать.
  Future<bool> _passesModeration(dynamic image) async {
    final res = await ImageModerationService.instance.check(image);
    if (!res.allowed) {
      // Фиксируем предупреждение; на 3-м — автобан на 48 часов.
      final uid = currentUser?.uid;
      var banned = false;
      if (uid != null) {
        final mod = ModerationService();
        banned = await mod.registerNsfwWarn(uid);
        mod.logImageModeration(
          uid: uid,
          source: 'client',
          category: res.category,
          reason: res.reason,
          banned: banned,
        );
      }
      if (!mounted) return false;
      if (banned) {
        _toast('Аккаунт заблокирован на 48 часов', isError: true);
        // Выкидываем из аккаунта: при следующем входе покажется бан-экран.
        Navigator.of(context, rootNavigator: true)
            .popUntil((r) => r.isFirst);
        await FirebaseAuth.instance.signOut();
        return false;
      }
      _toast('Фото не принято', isError: true);
      await showImageRejectedDialog(context, reason: res.reason);
      return false;
    }
    return true;
  }

  void _showImageSourceDialog(Function(ImageSource) onSourceSelected,
      {VoidCallback? onGif, String gifSubtitle = 'анимация в шапку, до 10 сек'}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Выберите источник',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Icon(Icons.photo_library_rounded,
                      color: scheme.primary),
                  title: const Text('Галерея'),
                  onTap: () {
                    Navigator.pop(context);
                    onSourceSelected(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: Icon(Icons.camera_alt_rounded,
                      color: scheme.primary),
                  title: const Text('Камера'),
                  onTap: () {
                    Navigator.pop(context);
                    onSourceSelected(ImageSource.camera);
                  },
                ),
                if (onGif != null)
                  ListTile(
                    leading: const Icon(Icons.gif_box_rounded,
                        color: Color(0xFFFFC042)),
                    title: const Text('GIF'),
                    subtitle: Text(gifSubtitle),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          Color(0xFFFFC042),
                          Color(0xFFFF8A3D),
                        ]),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'PRO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      onGif();
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _updateAvatar() async {
    if (currentUser == null) return;
    _showImageSourceDialog((source) async {
      setState(() => _isUpdatingAvatar = true);
      try {
        final image = await _imagePickerService.pickAndCrop(
          context: context,
          source: source,
          shape: CropShape.square,
          allowShapeChange: false,
          title: 'Фото профиля',
        );
        if (image != null) {
          if (!await _passesModeration(image)) return;
          final url =
              await _storageService.uploadUserPhoto(currentUser!.uid, image);
          if (url != null) {
            await _firestoreService.updateUserAvatar(currentUser!.uid, url);
            // Помечаем, что аватар прошёл проверку компьютерным зрением.
            await FirebaseFirestore.instance
                .collection('users')
                .doc(currentUser!.uid)
                .update({'avatarModerated': true});
            _toast('Фото профиля обновлено');
          }
        }
      } catch (e) {
        _toast('Ошибка: $e', isError: true);
      } finally {
        if (mounted) setState(() => _isUpdatingAvatar = false);
      }
    });
  }

  Future<void> _pickAndUploadCoverGif() async {
    if (currentUser == null) return;
    // GIF в шапку — только Pro (как и кастомная шапка).
    if (!await _ensureEntitled((e) => e.canCustomizeProfile)) return;
    setState(() => _isUploadingBanner = true);
    try {
      final picked = await _imagePickerService.pickGif();
      if (picked == null) return;
      if (picked == ImagePickerService.notGifSentinel) {
        _toast('Это не GIF. Выберите анимированный файл .gif', isError: true);
        return;
      }
      if (picked == ImagePickerService.gifTooLargeSentinel) {
        _toast(
            'GIF слишком большой. Максимум ${MediaLimits.mb(MediaLimits.maxGifBytes)} МБ.',
            isError: true);
        return;
      }
      // Строгая проверка длительности: парсим задержки кадров GIF.
      final Uint8List gifBytes =
          picked is File ? await picked.readAsBytes() : picked as Uint8List;
      final seconds = GifUtils.durationSeconds(gifBytes);
      if (seconds > 10.0) {
        _toast(
            'GIF длиннее 10 секунд (${seconds.toStringAsFixed(1)} с). '
            'Выберите короче.',
            isError: true);
        return;
      }
      if (!await _passesModeration(picked)) return;
      final url =
          await _storageService.uploadUserPhoto(currentUser!.uid, picked);
      if (url != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser!.uid)
            .update({'coverImageUrl': url});
        _toast('GIF-шапка обновлена');
      }
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUploadingBanner = false);
    }
  }

  Future<void> _pickAndUploadBanner() async {
    if (currentUser == null) return;
    // Кастомная шапка профиля — только Pro.
    if (!await _ensureEntitled((e) => e.canCustomizeProfile)) return;
    _showImageSourceDialog(onGif: _pickAndUploadCoverGif, (source) async {
      setState(() => _isUploadingBanner = true);
      try {
        final image = await _imagePickerService.pickAndCrop(
          context: context,
          source: source,
          shape: CropShape.banner,
          allowShapeChange: false,
          title: 'Шапка профиля',
        );
        if (image != null) {
          if (!await _passesModeration(image)) return;
          final url =
              await _storageService.uploadUserPhoto(currentUser!.uid, image);
          if (url != null) {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(currentUser!.uid)
                .update({'coverImageUrl': url});
            _toast('Шапка профиля обновлена');
          }
        }
      } catch (e) {
        _toast('Ошибка: $e', isError: true);
      } finally {
        if (mounted) setState(() => _isUploadingBanner = false);
      }
    });
  }

  Future<void> _addPhotoToAlbum() async {
    if (currentUser == null) return;
    // Лимит фото зависит от тарифа (free 3 / plus 9 / pro 20).
    final uid = currentUser!.uid;
    final me = await _firestoreService.getUserProfile(uid);
    final ent = me?.entitlements ?? Entitlements.free;
    final current = me?.photoAlbum?.length ?? 0;
    if (current >= ent.maxAlbumPhotos) {
      if (!mounted) return;
      final highlight = ent.tier == SubscriptionTier.pro
          ? SubscriptionTier.pro
          : (ent.tier == SubscriptionTier.plus
              ? SubscriptionTier.pro
              : SubscriptionTier.plus);
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => PaywallPage(highlight: highlight)),
      );
      return;
    }
    _showImageSourceDialog(
      onGif: _addGifToAlbum,
      gifSubtitle: 'анимированный GIF в альбом, до 10 сек',
      (source) async {
      setState(() => _isAddingPhoto = true);
      try {
        final image = await _imagePickerService.pickAndCrop(
          context: context,
          source: source,
          // Default to fully manual freeform crop with the grid handles —
          // pre-baked aspect templates are still accessible from the chip row.
          shape: CropShape.free,
          allowShapeChange: true,
          title: 'Фото в альбом',
        );
        if (image != null) {
          if (!await _passesModeration(image)) return;
          final url =
              await _storageService.uploadUserPhoto(currentUser!.uid, image);
          if (url != null) {
            await _firestoreService.addPhotoToAlbum(currentUser!.uid, url);
            _toast('Фото добавлено в альбом');
          }
        }
      } catch (e) {
        _toast('Ошибка: $e', isError: true);
      } finally {
        if (mounted) setState(() => _isAddingPhoto = false);
      }
    });
  }

  /// Добавление анимированного GIF в фотоальбом — только для Pro-подписки.
  Future<void> _addGifToAlbum() async {
    if (currentUser == null) return;
    // GIF в альбом — премиум-возможность (Pro).
    if (!await _ensureEntitled((e) => e.canUseGifs)) return;
    setState(() => _isAddingPhoto = true);
    try {
      final picked = await _imagePickerService.pickGif();
      if (picked == null) return;
      if (picked == ImagePickerService.notGifSentinel) {
        _toast('Это не GIF. Выберите анимированный файл .gif', isError: true);
        return;
      }
      if (picked == ImagePickerService.gifTooLargeSentinel) {
        _toast(
            'GIF слишком большой. Максимум ${MediaLimits.mb(MediaLimits.maxGifBytes)} МБ.',
            isError: true);
        return;
      }
      final Uint8List gifBytes =
          picked is File ? await picked.readAsBytes() : picked as Uint8List;
      final seconds = GifUtils.durationSeconds(gifBytes);
      if (seconds > 10.0) {
        _toast(
            'GIF длиннее 10 секунд (${seconds.toStringAsFixed(1)} с). '
            'Выберите короче.',
            isError: true);
        return;
      }
      if (!await _passesModeration(picked)) return;
      final url =
          await _storageService.uploadUserPhoto(currentUser!.uid, picked);
      if (url != null) {
        await _firestoreService.addPhotoToAlbum(currentUser!.uid, url);
        _toast('GIF добавлен в альбом');
      }
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isAddingPhoto = false);
    }
  }

  Future<void> _deletePhoto(String photoUrl) async {
    if (currentUser == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить фото?'),
        content: const Text('Это действие нельзя отменить.'),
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

    if (confirm == true) {
      try {
        await _storageService.deleteUserPhoto(photoUrl);
        await _firestoreService.removePhotoFromAlbum(
            currentUser!.uid, photoUrl);
        _toast('Фото удалено');
      } catch (e) {
        _toast('Ошибка: $e', isError: true);
      }
    }
  }

  void _showEditAboutDialog(String currentAbout) {
    final controller = TextEditingController(text: currentAbout);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Описание'),
          content: TextField(
            controller: controller,
            maxLines: 5,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Расскажите о себе…',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (currentUser != null) {
                  await _firestoreService.updateUserAbout(
                      currentUser!.uid, controller.text.trim());
                  if (mounted) Navigator.pop(context);
                  _toast('Описание обновлено');
                }
              },
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text('Вы уверены, что хотите выйти?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _authService.signOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? AppColors.error : scheme.inverseSurface,
      ),
    );
  }

  // ── Данные и аккаунт (GDPR) ──────────────────────────────────────────
  Widget _buildDataAndAccountCard() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.delete_forever_rounded,
                color: AppColors.error),
            title: const Text('Удалить аккаунт',
                style: TextStyle(color: AppColors.error)),
            subtitle: const Text('Удаляет профиль, фото и доступ навсегда'),
            onTap: _deleteAccountFlow,
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccountFlow() async {
    final passCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить аккаунт?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Это действие необратимо: профиль, фотографии и доступ будут '
              'удалены навсегда. Для подтверждения введите пароль.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                hintText: 'Пароль',
                prefixIcon: Icon(Icons.lock_outline_rounded, size: 20),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final password = passCtrl.text.trim();
    if (password.isEmpty) {
      _toast('Введите пароль', isError: true);
      return;
    }
    try {
      _toast('Удаление аккаунта…');
      await AccountService().deleteAccount(password: password);
      // После удаления authState переключит на экран входа автоматически.
    } on FirebaseAuthException catch (e) {
      _toast(
          e.code == 'wrong-password' || e.code == 'invalid-credential'
              ? 'Неверный пароль'
              : 'Не удалось удалить: ${e.message}',
          isError: true);
    } catch (e) {
      _toast('Не удалось удалить: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Пользователь не авторизован.')),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: StreamBuilder<UserModel>(
        stream: _profileStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
                child: CircularProgressIndicator(color: scheme.primary));
          }
          if (snapshot.hasError) {
            return Center(child: Text('Ошибка: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: Text('Профиль не найден'));
          }
          return _buildProfileView(snapshot.data!);
        },
      ),
    );
  }

  Widget _buildProfileView(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: Column(
          children: [
            Stack(
              children: [
                _buildHeaderCard(user),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 4,
                  right: 8,
                  child: Material(
                    color: Colors.black.withOpacity(0.25),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Выйти',
                      icon: const Icon(Icons.logout_rounded,
                          color: Colors.white),
                      onPressed: _handleLogout,
                    ),
                  ),
                ),
              ],
            ),
            const _ProfileTabBar(),
            Expanded(
              child: TabBarView(
                children: [
                  _buildAboutTab(user),
                  _buildPhotosTab(user),
                  _buildCardTab(user),
                  _buildMusicTab(user),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    const double avatarBoxSize = 108;
    const double bannerVerticalPadding = 28;
    const double bannerHeight =
        avatarBoxSize + 2 * bannerVerticalPadding;
    const double gapBelowBanner = 14;
    final topInset = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      color: scheme.surface,
      child: Column(
        children: [
          GestureDetector(
            onTap: _isUploadingBanner ? null : _pickAndUploadBanner,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: bannerHeight + topInset,
                  width: double.infinity,
                  padding: EdgeInsets.only(top: topInset),
                  decoration: BoxDecoration(
                    image: (user.coverImageUrl != null &&
                            user.coverImageUrl!.isNotEmpty)
                        ? DecorationImage(
                            image: NetworkImage(user.coverImageUrl!),
                            fit: BoxFit.cover,
                            onError: (_, __) {},
                          )
                        : null,
                    gradient: (user.coverImageUrl == null ||
                            user.coverImageUrl!.isEmpty)
                        ? LinearGradient(
                            colors: [
                              scheme.primary,
                              scheme.primary.withOpacity(0.78),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: _buildCenterAvatar(user),
                ),
                if (_isUploadingBanner)
                  Container(
                    height: bannerHeight + topInset,
                    width: double.infinity,
                    color: Colors.black.withOpacity(0.35),
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(color: Colors.white),
                  ),
                Positioned(
                  top: topInset + 8,
                  left: 8,
                  child: Material(
                    color: Colors.black.withOpacity(0.35),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Сменить шапку',
                      icon: const Icon(Icons.photo_camera_outlined,
                          color: Colors.white, size: 18),
                      onPressed:
                          _isUploadingBanner ? null : _pickAndUploadBanner,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: gapBelowBanner),

          Text(
            user.nameAndAge,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildUsernameChip(user),
              const SizedBox(width: 8),
              _OnlineToggleChip(uid: user.uid),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FriendsSearchPage(initialTab: 2),
              ),
            ),
            icon: const Icon(Icons.group_rounded, size: 18),
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurface,
              side: BorderSide(color: scheme.onSurface.withOpacity(0.15)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            label: const Text('Мои друзья'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildUsernameChip(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final username = user.username;
    final hasName = username != null && username.isNotEmpty;
    return InkWell(
      onTap: () => _showEditUsernameDialog(username),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: hasName
              ? scheme.primary.withOpacity(0.10)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.alternate_email_rounded,
              size: 13,
              color: hasName ? scheme.primary : scheme.onSurface.withOpacity(0.6),
            ),
            const SizedBox(width: 4),
            Text(
              hasName ? username : 'Выберите ник',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: hasName ? FontWeight.w600 : FontWeight.w500,
                color:
                    hasName ? scheme.primary : scheme.onSurface.withOpacity(0.7),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.edit_rounded,
              size: 11,
              color: scheme.onSurface.withOpacity(0.4),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditUsernameDialog(String? current) async {
    // Уникальный @username доступен с подписки Plus и выше.
    if (!await _ensureEntitled(
      (e) => e.canUseUniqueUsername,
      highlight: SubscriptionTier.plus,
    )) {
      return;
    }
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    final ctrl = TextEditingController(text: current ?? '');
    String? error;
    bool saving = false;
    final svc = UsernameService();

    await showDialog<void>(
      context: context,
      barrierDismissible: !saving,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text('Выберите ник'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                enabled: !saving,
                inputFormatters: const [],
                decoration: InputDecoration(
                  hintText: 'abc123_',
                  prefixText: '@',
                  errorText: error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ник уникальный. Латиница, цифры, точка, подчёркивание. От 3 до 20 символов.',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurface.withOpacity(0.6),
                  height: 1.35,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setS(() {
                        error = null;
                        saving = true;
                      });
                      try {
                        UsernameService.validateFormat(ctrl.text);
                        final uid = currentUser?.uid;
                        if (uid == null) {
                          throw StateError('Нет uid');
                        }
                        await svc.claim(uid: uid, username: ctrl.text);
                        if (mounted) Navigator.pop(ctx);
                      } catch (e) {
                        setS(() {
                          error = e.toString().replaceFirst('Exception: ', '');
                          saving = false;
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
              ),
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Сохранить'),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildCenterAvatar(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final hasAvatar =
        user.avatarUrl != null && user.avatarUrl!.isNotEmpty;
    const double avatarSize = 96;

    return SizedBox(
      width: avatarSize + 12,
      height: avatarSize + 12,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: _updateAvatar,
            child: Container(
              width: avatarSize,
              height: avatarSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.surfaceContainerHighest,
                border: Border.all(
                  color: scheme.surface,
                  width: 4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
                image: hasAvatar
                    ? DecorationImage(
                        image: NetworkImage(user.avatarUrl!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: hasAvatar
                  ? null
                  : Icon(
                      Icons.person_rounded,
                      color: scheme.onSurface.withOpacity(0.4),
                      size: 44,
                    ),
            ),
          ),
          if (_isUpdatingAvatar)
            Container(
              width: avatarSize,
              height: avatarSize,
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            )
          else
            Positioned(
              right: 4,
              bottom: 4,
              child: GestureDetector(
                onTap: _updateAvatar,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: scheme.surface, width: 2),
                  ),
                  child: const Icon(Icons.camera_alt_rounded,
                      color: Colors.white, size: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAboutTab(UserModel user) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        _buildAboutSection(user.about ?? ''),
        const SizedBox(height: 12),
        _buildSubscriptionCard(user),
        const SizedBox(height: 12),
        _buildAvatarFrameCard(user),
        const SizedBox(height: 12),
        _buildVerificationSection(user),
        const SizedBox(height: 12),
        const PrivacySettingsSection(),
        const SizedBox(height: 12),
        _buildDoNotDisturbCard(),
        const SizedBox(height: 12),
        _buildNotificationsCard(),
        const SizedBox(height: 12),
        _buildBlockedCard(),
        const SizedBox(height: 12),
        _buildThemeToggleCard(),
        const SizedBox(height: 12),
        _buildDataAndAccountCard(),
      ],
    );
  }

  Widget _buildDoNotDisturbCard() {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: DndService.instance.enabled,
      builder: (context, on, _) {
        return _CardContainer(
          onTap: () => DndService.instance.toggle(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (on ? AppColors.brand : scheme.onSurface)
                      .withOpacity(on ? 0.12 : 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  on
                      ? Icons.do_not_disturb_on_rounded
                      : Icons.do_not_disturb_off_outlined,
                  color: on
                      ? AppColors.brand
                      : scheme.onSurface.withOpacity(0.6),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Не беспокоить',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      on
                          ? 'Уведомления скрыты'
                          : 'Показывать уведомления',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch.adaptive(
                value: on,
                activeColor: AppColors.brand,
                onChanged: (v) => DndService.instance.set(v),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAvatarFrameCard(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final frame = AvatarFrame.byId(user.avatarFrame);
    final subtitle = frame.kind == AvatarFrameKind.none
        ? 'Оформите свой кружок на карте'
        : 'Текущая: ${frame.label}';
    return _CardContainer(
      onTap: () async {
        final result = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => AvatarFramePage(user: user)),
        );
        // Профиль обновится через стрим; перерисуем сразу для отзывчивости.
        if (result != null && mounted) setState(() {});
      },
      child: Row(
        children: [
          AvatarFrameView(
            frameId: user.avatarFrame,
            size: 48,
            imageUrl: user.mainPhoto,
            initial: user.name,
            animate: false,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Рамка аватара',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(Icons.chevron_right_rounded,
              color: scheme.onSurface.withOpacity(0.4)),
        ],
      ),
    );
  }

  Widget _buildNotificationsCard() {
    final scheme = Theme.of(context).colorScheme;
    return _CardContainer(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotificationSettingsPage()),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.notifications_active_rounded,
                color: scheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Уведомления',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Разделы: сообщения, лайки, карта',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurface.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(Icons.chevron_right_rounded,
              color: scheme.onSurface.withOpacity(0.4)),
        ],
      ),
    );
  }

  Widget _buildThemeToggleCard() {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        final isDark = themeController.isDark;
        return _CardContainer(
          onTap: () => themeController.toggle(),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Тёмная тема',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDark ? 'Включена' : 'Выключена',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SunMoonToggle(
                isDark: isDark,
                onChanged: (_) => themeController.toggle(),
                size: SunMoonToggleSize.large,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAboutSection(String about) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withOpacity(0.5);
    return _CardContainer(
      onTap: () => _showEditAboutDialog(about),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'О себе',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              Icon(Icons.edit_outlined, size: 18, color: muted),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            about.isEmpty ? 'Расскажите о себе…' : about,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: about.isEmpty ? muted : scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  static const _ruMonths = [
    'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'
  ];

  String _formatDate(DateTime d) =>
      '${d.day} ${_ruMonths[d.month - 1]} ${d.year}';

  void _openPaywall(SubscriptionTier tier) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaywallPage(
          highlight: tier == SubscriptionTier.pro
              ? SubscriptionTier.pro
              : (tier == SubscriptionTier.plus
                  ? SubscriptionTier.pro
                  : SubscriptionTier.plus),
        ),
      ),
    );
  }

  Widget _buildSubscriptionCard(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final tier = user.activeTier;
    final isPaid = tier.isPaid;

    if (!isPaid) {
      return _CardContainer(
        onTap: () => _openPaywall(tier),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.workspace_premium_rounded,
                  color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Spark Premium',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface)),
                  const SizedBox(height: 2),
                  Text('Откройте все возможности приложения',
                      style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurface.withOpacity(0.65))),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 14, color: scheme.onSurface.withOpacity(0.5)),
          ],
        ),
      );
    }

    final until = user.subscriptionUntil;
    final cancelled = user.subscriptionCancelled;
    final card = user.paymentCard;
    return _CardContainer(
      onTap: () => _openManageSubscription(user),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.workspace_premium_rounded,
                    color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Spark ${tier.label}',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: (cancelled
                                    ? AppColors.warning
                                    : AppColors.success)
                                .withOpacity(0.14),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(cancelled ? 'Отменена' : 'Активна',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: cancelled
                                      ? AppColors.warning
                                      : AppColors.success)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cancelled && until != null
                          ? 'Активна до ${_formatDate(until)} · продление выключено'
                          : until != null
                              ? 'Продлится ${_formatDate(until)}'
                              : 'Подписка активна',
                      style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurface.withOpacity(0.65)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 14, color: scheme.onSurface.withOpacity(0.5)),
            ],
          ),
          if (card != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: scheme.onSurface.withOpacity(0.08)),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.credit_card_rounded,
                    size: 18, color: scheme.onSurface.withOpacity(0.55)),
                const SizedBox(width: 10),
                Text('${card.brand} ${card.masked}',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface.withOpacity(0.8))),
                const Spacer(),
                if (card.expLabel != null)
                  Text(card.expLabel!,
                      style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurface.withOpacity(0.5))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openManageSubscription(UserModel user) async {
    final tier = user.activeTier;
    final until = user.subscriptionUntil;
    final cancelled = user.subscriptionCancelled;
    final card = user.paymentCard;
    final scheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Icon(Icons.workspace_premium_rounded,
                        color: scheme.primary, size: 26),
                    const SizedBox(width: 10),
                    Text('Управление подпиской',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface)),
                  ],
                ),
                const SizedBox(height: 18),
                _manageRow(
                  scheme,
                  icon: Icons.star_rounded,
                  title: 'Тариф',
                  value: 'Spark ${tier.label}',
                ),
                if (until != null)
                  _manageRow(
                    scheme,
                    icon: Icons.event_available_rounded,
                    title: 'Действует до',
                    value: _formatDate(until),
                  ),
                _manageRow(
                  scheme,
                  icon: Icons.autorenew_rounded,
                  title: 'Продление',
                  value: cancelled ? 'Отключено' : 'Включено',
                ),
                _manageRow(
                  scheme,
                  icon: Icons.credit_card_rounded,
                  title: 'Карта оплаты',
                  value: card != null
                      ? '${card.brand} ${card.masked}'
                      : 'Не привязана',
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _openPaywall(tier);
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Изменить план'),
                  ),
                ),
                const SizedBox(height: 10),
                if (cancelled) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      until != null
                          ? 'Подписка отменена. Доступ сохранится до '
                              '${_formatDate(until)}, затем тариф станет '
                              'бесплатным. Списаний больше не будет.'
                          : 'Подписка отменена. Списаний больше не будет.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: scheme.onSurface.withOpacity(0.7),
                      ),
                    ),
                  ),
                ] else ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        _confirmCancelSubscription(until);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: BorderSide(
                            color: AppColors.error.withOpacity(0.4)),
                      ),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Отменить подписку'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    until != null
                        ? 'Доступ сохранится до конца оплаченного периода '
                            '(${_formatDate(until)}). Списаний больше не будет.'
                        : 'Доступ сохранится до конца оплаченного периода. '
                            'Списаний больше не будет.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: scheme.onSurface.withOpacity(0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _manageRow(ColorScheme scheme,
      {required IconData icon,
      required String title,
      required String value}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurface.withOpacity(0.55)),
          const SizedBox(width: 12),
          Text(title,
              style: TextStyle(
                  fontSize: 14, color: scheme.onSurface.withOpacity(0.6))),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface)),
        ],
      ),
    );
  }

  Future<void> _confirmCancelSubscription(DateTime? until) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Отменить подписку?'),
        content: Text(
          until != null
              ? 'Списания прекратятся, но платные функции останутся доступны '
                  'до ${_formatDate(until)}. После этой даты тариф станет '
                  'бесплатным.'
              : 'Списания прекратятся. Доступ к платным функциям сохранится '
                  'до конца оплаченного периода.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Оставить'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Отменить подписку'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await SubscriptionService.instance.cancel();
      if (!mounted) return;
      _toast(until != null
          ? 'Подписка отменена · активна до ${_formatDate(until)}'
          : 'Подписка отменена');
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось отменить: $e', isError: true);
    }
  }

  Widget _buildBlockedCard() {
    final scheme = Theme.of(context).colorScheme;
    return _CardContainer(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const BlockedUsersPage()),
        );
      },
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.error.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.block_rounded, color: AppColors.error),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Заблокированные',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface)),
                const SizedBox(height: 2),
                Text('Список тех, кого вы заблокировали',
                    style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withOpacity(0.65))),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_ios_rounded,
              size: 14, color: scheme.onSurface.withOpacity(0.5)),
        ],
      ),
    );
  }

  Widget _buildVerificationSection(UserModel user) {
    final status = user.verificationStatus;

    if (status == VerificationStatus.approved ||
        status == VerificationStatus.pending ||
        status == VerificationStatus.autoPending) {
      return _buildVerificationStatusCard(status);
    }

    
    return StreamBuilder<bool>(
      stream: _mlEnabledStream(),
      initialData: true,
      builder: (context, snap) {
        final mlEnabled = snap.data ?? true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (status == VerificationStatus.rejected)
              _buildRejectedBanner(),
            const SizedBox(height: 4),
            _buildQuickVerificationCard(mlEnabled),
            const SizedBox(height: 10),
            _buildManualVerificationCard(),
          ],
        );
      },
    );
  }

  Stream<bool> _mlEnabledStream() {
    return FirebaseFirestore.instance
        .collection('settings')
        .doc('verification')
        .snapshots()
        .map((doc) => doc.data()?['mlEnabled'] as bool? ?? true);
  }

  Widget _buildRejectedBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.error.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withOpacity(0.25)),
      ),
      child: const Row(
        children: [
          Icon(Icons.error_outline_rounded, color: AppColors.error, size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Верификация отклонена. Попробуйте снова.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickVerificationCard(bool mlEnabled) {
    final scheme = Theme.of(context).colorScheme;
    const green = Color(0xFF22C55E);

    if (!mlEnabled) {
      
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.lock_rounded,
                  color: scheme.onSurface.withOpacity(0.4)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('Быстрая проверка',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface.withOpacity(0.45),
                        )),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('Недоступно',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface.withOpacity(0.45),
                          )),
                    ),
                  ]),
                  const SizedBox(height: 3),
                  Text('ИИ-проверка временно недоступна',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurface.withOpacity(0.4))),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => const VerificationPage(mode: VerificationMode.auto)),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: green.withOpacity(0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: green.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: green.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.bolt_rounded, color: green, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Text('Быстрая проверка',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF166534),
                          )),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: green.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('Рекомендовано',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF166534),
                            )),
                      ),
                    ]),
                    const SizedBox(height: 3),
                    Text('ML-проверка за 5–10 минут',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: green.withOpacity(0.85))),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 14, color: green.withOpacity(0.6)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildManualVerificationCard() {
    const yellow = Color(0xFFF59E0B);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => const VerificationPage(mode: VerificationMode.manual)),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: yellow.withOpacity(0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: yellow.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: yellow.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.assignment_ind_rounded,
                    color: yellow, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ручная проверка',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        )),
                    const SizedBox(height: 3),
                    Text('Модератор рассмотрит за 24 часа',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: yellow.withOpacity(0.85))),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 14, color: yellow.withOpacity(0.6)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVerificationStatusCard(VerificationStatus status) {
    final scheme = Theme.of(context).colorScheme;
    String title;
    String subtitle;
    Color color;
    IconData icon;

    switch (status) {
      case VerificationStatus.approved:
        title = 'Профиль подтверждён';
        subtitle = 'Синяя галочка активна';
        color = AppColors.success;
        icon = Icons.verified_rounded;
        break;
      case VerificationStatus.pending:
        title = 'На ручной проверке';
        subtitle = 'Обычно до 24 часов';
        color = AppColors.warning;
        icon = Icons.hourglass_bottom_rounded;
        break;
      case VerificationStatus.autoPending:
        title = 'Идёт ML-проверка';
        subtitle = 'Результат через 5–10 минут';
        color = AppColors.brand;
        icon = Icons.bolt_rounded;
        break;
      default:
        return const SizedBox.shrink();
    }

    return _CardContainer(
      onTap: null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withOpacity(0.65))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosTab(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final album = user.photoAlbum ?? const <String>[];
    final ent = user.entitlements;
    final maxPhotos = ent.maxAlbumPhotos;
    final tiles =
        AlbumLayout.reconcile(album, user.albumLayout ?? const <AlbumTile>[]);
    // Счётчик считает занятые ячейки сетки: крупная плитка 2×2 = 4, 3×3 = 9.
    final usedCells = tiles.fold<int>(0, (acc, t) => acc + t.w * t.h);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Фотоальбом',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface),
            ),
            Text(
              '$usedCells/$maxPhotos',
              style: TextStyle(
                  fontSize: 14, color: scheme.onSurface.withOpacity(0.65)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (tiles.isEmpty)
          _emptyAlbumBox()
        else
          AlbumGridView(
            tiles: tiles,
            onLongPressIndex: (i) {
              if (i >= 0 && i < tiles.length) _deletePhoto(tiles[i].url);
            },
          ),
        const SizedBox(height: 14),
        // «Добавить фото» и «Конструктор» — в одном ряду.
        Row(
          children: [
            Expanded(child: _addPhotoBar()),
            const SizedBox(width: 10),
            _albumEditorButton(ent.canCustomizeAlbumGrid),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Удерживайте фото, чтобы удалить. «Конструктор» — крупные плитки и '
          'свой порядок фото.',
          style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: scheme.onSurface.withOpacity(0.5)),
        ),
      ],
    );
  }

  /// Кнопка «Конструктор» рядом с «Добавить фото». Гейтинг (Plus) выполняет
  /// сам [_openAlbumEditor]; если уровень ниже — на кнопке висит замок.
  Widget _albumEditorButton(bool unlocked) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _openAlbumEditor,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.grid_view_rounded,
                size: 19, color: scheme.onSurface.withOpacity(0.8)),
            const SizedBox(width: 8),
            Text('Конструктор',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface)),
            if (!unlocked) ...[
              const SizedBox(width: 6),
              Icon(Icons.lock_rounded,
                  size: 13, color: scheme.onSurface.withOpacity(0.45)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _emptyAlbumBox() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 140,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.photo_library_outlined,
              size: 30, color: scheme.onSurface.withOpacity(0.4)),
          const SizedBox(height: 8),
          Text('Альбом пуст',
              style: TextStyle(
                  fontSize: 14, color: scheme.onSurface.withOpacity(0.6))),
        ],
      ),
    );
  }

  Widget _addPhotoBar() {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _isAddingPhoto ? null : _addPhotoToAlbum,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: scheme.primary.withOpacity(0.10),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: _isAddingPhoto
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: scheme.primary),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate_outlined,
                      size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text('Добавить фото',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary)),
                ],
              ),
      ),
    );
  }

  /// Открывает конструктор сетки альбома. Доступен с уровня Plus —
  /// иначе показываем экран подписки.
  Future<void> _openAlbumEditor() async {
    final uid = currentUser?.uid;
    if (uid == null) return;
    if (!await _ensureEntitled((e) => e.canCustomizeAlbumGrid,
        highlight: SubscriptionTier.plus)) {
      return;
    }
    final me = await _firestoreService.getUserProfile(uid);
    if (me == null || !mounted) return;
    final initial = AlbumLayout.reconcile(
        me.photoAlbum ?? const [], me.albumLayout ?? const []);
    final initialUrls = initial.map((t) => t.url).toSet();
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AlbumGridEditorPage(
          initialTiles: initial,
          entitlements: me.entitlements,
          onPickPhoto: _pickPhotoUrlFromGallery,
          onPickGif: _pickGifUrl,
          onSave: (tiles) async {
            // Удаляем из хранилища фото, которых больше нет в раскладке.
            final remaining = tiles.map((t) => t.url).toSet();
            for (final url in initialUrls) {
              if (!remaining.contains(url)) {
                try {
                  await _storageService.deleteUserPhoto(url);
                } catch (_) {}
              }
            }
            await _firestoreService.saveAlbum(uid, tiles);
          },
        ),
      ),
    );
  }

  /// Выбор+модерация+загрузка обычного фото. Возвращает URL или null.
  Future<String?> _pickPhotoUrlFromGallery() async {
    if (currentUser == null) return null;
    try {
      final image = await _imagePickerService.pickAndCrop(
        context: context,
        source: ImageSource.gallery,
        shape: CropShape.free,
        allowShapeChange: true,
        title: 'Фото в альбом',
      );
      if (image == null) return null;
      if (!await _passesModeration(image)) return null;
      return await _storageService.uploadUserPhoto(currentUser!.uid, image);
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
      return null;
    }
  }

  /// Выбор+проверка+загрузка GIF. Возвращает URL или null.
  Future<String?> _pickGifUrl() async {
    if (currentUser == null) return null;
    try {
      final picked = await _imagePickerService.pickGif();
      if (picked == null) return null;
      if (picked == ImagePickerService.notGifSentinel) {
        _toast('Это не GIF. Выберите анимированный файл .gif', isError: true);
        return null;
      }
      if (picked == ImagePickerService.gifTooLargeSentinel) {
        _toast(
            'GIF слишком большой. Максимум ${MediaLimits.mb(MediaLimits.maxGifBytes)} МБ.',
            isError: true);
        return null;
      }
      final Uint8List gifBytes =
          picked is File ? await picked.readAsBytes() : picked as Uint8List;
      final seconds = GifUtils.durationSeconds(gifBytes);
      if (seconds > 10.0) {
        _toast(
            'GIF длиннее 10 секунд (${seconds.toStringAsFixed(1)} с). Выберите короче.',
            isError: true);
        return null;
      }
      if (!await _passesModeration(picked)) return null;
      return await _storageService.uploadUserPhoto(currentUser!.uid, picked);
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
      return null;
    }
  }

  // ── Вкладка «Карточка» ───────────────────────────────────────────────
  Widget _buildCardTab(UserModel user) {
    return ProfileCardTab(
      user: user,
      editable: true,
      busy: _isUpdatingCard,
      // GIF на карточке доступен любой платной подписке (Plus или Pro).
      canUseGif: user.isPlus,
      onChangeCover: _changeCardCover,
      onSetGif: _setCardGif,
      onReset: user.hasCustomCard ? _resetCard : null,
    );
  }

  /// Сменить обложку карточки своим фото — доступно всем.
  Future<void> _changeCardCover() async {
    if (currentUser == null) return;
    _showImageSourceDialog(
      onGif: _setCardGif,
      gifSubtitle: 'анимированная обложка карточки, до 10 сек',
      (source) async {
        setState(() => _isUpdatingCard = true);
        try {
          final image = await _imagePickerService.pickAndCrop(
            context: context,
            source: source,
            shape: CropShape.free,
            allowShapeChange: true,
            title: 'Обложка карточки',
          );
          if (image != null) {
            if (!await _passesModeration(image)) return;
            final url = await _storageService.uploadUserPhoto(
                currentUser!.uid, image);
            if (url != null) {
              await _firestoreService.updateUserCard(currentUser!.uid,
                  cardUrl: url, animated: false);
              _toast('Обложка карточки обновлена');
            }
          }
        } catch (e) {
          _toast('Ошибка: $e', isError: true);
        } finally {
          if (mounted) setState(() => _isUpdatingCard = false);
        }
      },
    );
  }

  /// Поставить GIF-обложку карточки — для PRO/PLUS.
  Future<void> _setCardGif() async {
    if (currentUser == null) return;
    // GIF на карточке — любая платная подписка (Plus или Pro).
    if (!await _ensureEntitled((e) => e.tier.isPaid,
        highlight: SubscriptionTier.plus)) {
      return;
    }
    setState(() => _isUpdatingCard = true);
    try {
      final picked = await _imagePickerService.pickGif();
      if (picked == null) return;
      if (picked == ImagePickerService.notGifSentinel) {
        _toast('Это не GIF. Выберите анимированный файл .gif', isError: true);
        return;
      }
      if (picked == ImagePickerService.gifTooLargeSentinel) {
        _toast(
            'GIF слишком большой. Максимум ${MediaLimits.mb(MediaLimits.maxGifBytes)} МБ.',
            isError: true);
        return;
      }
      final Uint8List gifBytes =
          picked is File ? await picked.readAsBytes() : picked as Uint8List;
      final seconds = GifUtils.durationSeconds(gifBytes);
      if (seconds > 10.0) {
        _toast(
            'GIF длиннее 10 секунд (${seconds.toStringAsFixed(1)} с). Выберите короче.',
            isError: true);
        return;
      }
      if (!await _passesModeration(picked)) return;
      final url =
          await _storageService.uploadUserPhoto(currentUser!.uid, picked);
      if (url != null) {
        await _firestoreService.updateUserCard(currentUser!.uid,
            cardUrl: url, animated: true);
        _toast('GIF-обложка карточки обновлена');
      }
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUpdatingCard = false);
    }
  }

  /// Сбросить обложку карточки на аватар по умолчанию.
  Future<void> _resetCard() async {
    if (currentUser == null) return;
    setState(() => _isUpdatingCard = true);
    try {
      await _firestoreService.updateUserCard(currentUser!.uid, cardUrl: null);
      _toast('Карточка сброшена на аватар');
    } catch (e) {
      _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUpdatingCard = false);
    }
  }

  Widget _buildMusicTab(UserModel user) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withOpacity(0.65);
    final albums = user.favoriteAlbums ?? const <FavoriteAlbum>[];
    const maxAlbums = 12;
    final canAdd = albums.length < maxAlbums;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Любимая музыка',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            Text(
              '${albums.length}/$maxAlbums',
              style: TextStyle(
                fontSize: 14,
                color: muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Любимые альбомы. Подскажет людям, подходят ли вы по вкусу.',
          style: TextStyle(
            fontSize: 12.5,
            color: muted,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 14),
        if (albums.isEmpty && canAdd)
          _buildMusicEmptyState()
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: albums.length + (canAdd ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == albums.length && canAdd) {
                return _buildAddAlbumTile();
              }
              return _buildAlbumTile(albums[index]);
            },
          ),
      ],
    );
  }

  Widget _buildMusicEmptyState() {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withOpacity(0.65);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Icon(Icons.library_music_outlined,
              size: 40, color: scheme.onSurface.withOpacity(0.5)),
          const SizedBox(height: 10),
          Text(
            'Пока пусто',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Добавь любимые альбомы — это лучший способ рассказать о себе без слов.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _openAlbumPicker,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Добавить альбом'),
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              elevation: 0,
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddAlbumTile() {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _openAlbumPicker,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).dividerColor,
            style: BorderStyle.solid,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle_outline_rounded,
                size: 32, color: scheme.onSurface.withOpacity(0.5)),
            const SizedBox(height: 6),
            Text(
              'Добавить\nальбом',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withOpacity(0.65),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumTile(FavoriteAlbum album) {
    return GestureDetector(
      onLongPress: () => _confirmRemoveAlbum(album),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (album.imageUrl != null && album.imageUrl!.isNotEmpty)
              Image.network(
                album.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _albumFallback(album),
              )
            else
              _albumFallback(album),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.65),
                    ],
                    stops: const [0.55, 1.0],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    album.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: Material(
                color: Colors.black.withOpacity(0.55),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _confirmRemoveAlbum(album),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _albumFallback(FavoriteAlbum album) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A4A55), Color(0xFF1E1E24)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.album_rounded,
          color: Colors.white54, size: 44),
    );
  }

  Future<void> _openAlbumPicker() async {
    if (currentUser == null) return;
    final user = await _firestoreService.getUserProfile(currentUser!.uid);
    final existing = user?.favoriteAlbums ?? const <FavoriteAlbum>[];
    if (!mounted) return;
    final picked = await Navigator.push<FavoriteAlbum>(
      context,
      MaterialPageRoute(
        builder: (_) => AlbumPickerPage(alreadyAdded: existing),
      ),
    );
    if (picked == null || !mounted) return;
    try {
      await _firestoreService.addFavoriteAlbum(currentUser!.uid, picked);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('«${picked.name}» добавлен в твою музыку'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Не удалось сохранить: $e'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _confirmRemoveAlbum(FavoriteAlbum album) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Убрать альбом?'),
        content: Text('«${album.name}» — ${album.artist}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Убрать'),
          ),
        ],
      ),
    );
    if (ok != true || currentUser == null) return;
    try {
      await _firestoreService.removeFavoriteAlbum(
          currentUser!.uid, album);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Ошибка: $e'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}

class _CardContainer extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _CardContainer({Key? key, required this.child, this.onTap})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ProfileTabBar extends StatelessWidget implements PreferredSizeWidget {
  const _ProfileTabBar({Key? key}) : super(key: key);

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      child: TabBar(
        indicatorColor: scheme.primary,
        indicatorWeight: 2.5,
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurface.withOpacity(0.5),
        labelStyle:
            const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        tabs: const [
          Tab(text: 'Обо мне'),
          Tab(text: 'Фото'),
          Tab(text: 'Карточка'),
          Tab(text: 'Музыка'),
        ],
      ),
    );
  }
}

/// Чип-переключатель статуса «в сети» рядом с ником в своём профиле.
class _OnlineToggleChip extends StatelessWidget {
  const _OnlineToggleChip({required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final service = PrivacyService();
    return StreamBuilder<PrivacySettings>(
      stream: service.watch(uid),
      initialData: const PrivacySettings(),
      builder: (context, snap) {
        final on = snap.data?.showOnline ?? true;
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => service.update(
            uid,
            (snap.data ?? const PrivacySettings()).copyWith(showOnline: !on),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: on
                  ? const Color(0xFF2EE6A1).withOpacity(0.14)
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: on
                        ? const Color(0xFF2EE6A1)
                        : scheme.onSurface.withOpacity(0.35),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  on ? 'В сети' : 'Скрыт',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: on
                        ? const Color(0xFF18A86B)
                        : scheme.onSurface.withOpacity(0.6),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  on ? Icons.check_rounded : Icons.visibility_off_rounded,
                  size: 12,
                  color: on
                      ? const Color(0xFF18A86B)
                      : scheme.onSurface.withOpacity(0.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
