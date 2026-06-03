
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/services/image_moderation_service.dart';
import 'package:dating_app/services/moderation_service.dart';
import 'package:dating_app/services/image_picker_service.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/widgets/image_rejected_dialog.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:dating_app/utils/app_logger.dart';
import 'package:dating_app/widgets/image_cropper_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ProfileSetupPage extends StatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage>
    with SingleTickerProviderStateMixin {
  static const _totalSteps = 3;

  /// Что важно пользователю при подборе — сразу задаёт вектор `taste`,
  /// чтобы алгоритм SPARK 2.0 понимал предпочтения с первого дня.
  final Set<String> _importance = <String>{};

  final _formKey = GlobalKey<FormState>();
  final _storageService = StorageService();
  final _imageService = ImagePickerService();

  late TabController _tabController;
  int _currentStep = 0;
  bool _isLoading = false;

  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _aboutController = TextEditingController();

  Gender? _selectedGender;
  final List<dynamic> _selectedPhotos = [];
  dynamic _coverImage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _totalSteps, vsync: this);
    _tabController.addListener(_handleTabChange);
    _loadUserData();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  void _handleTabChange() {
    if (_tabController.indexIsChanging) {
      setState(() => _currentStep = _tabController.index);
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    if (!mounted) return;
    final data = doc.data();
    if (data?['name'] != null) _nameController.text = data!['name'];
  }

  Future<void> _pickPhotos() async {
    if (_selectedPhotos.length >= 6) {
      _toast('Максимум 6 фотографий', isError: true);
      return;
    }
    try {
      final image = await _imageService.pickAndCrop(
        context: context,
        source: ImageSource.gallery,
        shape: CropShape.square,
        allowShapeChange: false,
        title: 'Фото профиля',
      );
      if (image == null) return;
      setState(() => _selectedPhotos.add(image));
    } catch (e, st) {
      AppLogger.e('ProfileSetup', 'Ошибка при выборе фото',
          error: e, stackTrace: st);
      _toast('Не удалось выбрать фото', isError: true);
    }
  }

  Future<void> _pickCoverImage() async {
    try {
      final image = await _imageService.pickAndCrop(
        context: context,
        source: ImageSource.gallery,
        shape: CropShape.banner,
        allowShapeChange: false,
        title: 'Шапка профиля',
      );
      if (image == null) return;
      setState(() => _coverImage = image);
    } catch (_) {
      _toast('Не удалось выбрать обложку', isError: true);
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      _toast('Заполните имя и возраст', isError: true);
      _goTo(0);
      return;
    }

    if (_selectedPhotos.isEmpty) {
      _toast('Добавьте хотя бы одно фото', isError: true);
      _goTo(1);
      return;
    }

    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final about = _aboutController.text.trim();

    if (age == null || age < 18 || age > 100) {
      _toast('Возраст должен быть от 18 до 100', isError: true);
      _goTo(0);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Пользователь не авторизован');

      // Модерация всех выбранных фото через Cloud Vision до загрузки.
      _toast('Проверка фотографий…');
      for (final photo in _selectedPhotos) {
        final res = await ImageModerationService.instance.check(photo);
        if (!res.allowed) {
          final mod = ModerationService();
          final banned = await mod.registerNsfwWarn(user.uid);
          mod.logImageModeration(
            uid: user.uid,
            source: 'client',
            category: res.category,
            reason: res.reason,
            banned: banned,
          );
          if (mounted) setState(() => _isLoading = false);
          if (!mounted) return;
          if (banned) {
            await FirebaseAuth.instance.signOut();
            return;
          }
          await showImageRejectedDialog(context, reason: res.reason);
          return;
        }
      }

      _toast('Загрузка фотографий…');

      final photoResults = await Future.wait(
        _selectedPhotos.map(
          (photo) => _storageService.uploadUserPhoto(user.uid, photo),
        ),
      );
      final photos = photoResults.whereType<String>().toList();
      if (photos.isEmpty) throw Exception('Не удалось загрузить фото');

      String? coverUrl;
      if (_coverImage != null) {
        final coverRes =
            await ImageModerationService.instance.check(_coverImage);
        if (!coverRes.allowed) {
          setState(() => _isLoading = false);
          if (!mounted) return;
          await showImageRejectedDialog(context, reason: coverRes.reason);
          return;
        }
        coverUrl =
            await _storageService.uploadCoverImage(user.uid, _coverImage);
      }

      // Геолокация для подбора по стране (best-effort, без блокировки регистрации).
      LocationData? geo;
      try {
        geo = await LocationService().getCurrentLocation();
      } catch (_) {}

      final data = <String, dynamic>{
        'name': name,
        'age': age,
        'gender': _selectedGender?.toString().split('.').last ?? 'other',
        'about': about.isNotEmpty ? about : null,
        'avatarUrl': photos.first,
        'coverImageUrl': coverUrl,
        'photoAlbum': photos,
        if (geo != null) 'country': geo.country,
        if (geo != null) 'city': geo.city,
        if (geo != null) 'location': GeoPoint(geo.latitude, geo.longitude),
        'isProfileComplete': true,
        'createdAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
        'isOnline': true,
        'isVerified': false,
        'verificationStatus': 'notSubmitted',
        // Стартовый вектор предпочтений для алгоритма подбора SPARK 2.0:
        // выбранные пользователем критерии получают повышенную важность.
        'taste': {
          for (final k in const [
            'geo',
            'age',
            'music',
            'activity',
            'verify',
            'complete'
          ])
            k: _importance.contains(k) ? 0.85 : 0.5,
        },
        'desirability': 1000.0,
        'swipeCount': 0,
        'likeRate': 0.5,
      };

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(data, SetOptions(merge: true));

      if (!mounted) return;
      _toast('Профиль создан');

      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainNavigationPage()),
        (_) => false,
      );
    } catch (e, st) {
      AppLogger.e('ProfileSetup', 'Ошибка сохранения профиля',
          error: e, stackTrace: st);
      if (mounted) _toast('Ошибка: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goTo(int step) {
    setState(() => _currentStep = step);
    _tabController.animateTo(step);
  }

  void _toast(String message, {bool isError = false}) {
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(color: scheme.surface),
        ),
        backgroundColor:
            isError ? AppColors.error : scheme.onSurface,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Настройка профиля'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: LinearProgressIndicator(
            value: (_currentStep + 1) / _totalSteps,
            minHeight: 2,
            backgroundColor: Theme.of(context).dividerColor,
            valueColor:
                AlwaysStoppedAnimation(Theme.of(context).colorScheme.primary),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: TabBarView(
          controller: _tabController,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _buildBasicInfoStep(),
            _buildPhotosStep(),
            _buildPreferencesStep(),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildStepHeader(int step, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Шаг $step из $_totalSteps',
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 15,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
          ),
        ),
      ],
    );
  }

  Widget _buildBasicInfoStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(1, 'О вас', 'Расскажите коротко о себе'),
          const SizedBox(height: 28),
          _label('Имя'),
          TextFormField(
            controller: _nameController,
            decoration:
                const InputDecoration(hintText: 'Как к вам обращаться'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Введите имя' : null,
          ),
          const SizedBox(height: 18),
          _label('Возраст'),
          TextFormField(
            controller: _ageController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: '18+'),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Введите возраст';
              final age = int.tryParse(v.trim());
              if (age == null || age < 18 || age > 100) {
                return 'Возраст должен быть от 18 до 100';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),
          _label('Пол'),
          Row(
            children: [
              Expanded(
                  child: _genderChip('Мужской', Icons.male, Gender.male)),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      _genderChip('Женский', Icons.female, Gender.female)),
            ],
          ),
          const SizedBox(height: 18),
          _label('О себе'),
          TextFormField(
            controller: _aboutController,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Хобби, интересы, о чём любите поговорить',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(2, 'Фотографии', 'До 6 снимков + обложка'),
          const SizedBox(height: 28),
          _label('Обложка'),
          _coverPicker(),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: _label('Фото (${_selectedPhotos.length}/6)')),
              if (_selectedPhotos.length < 6)
                TextButton.icon(
                  onPressed: _pickPhotos,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Добавить'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_selectedPhotos.isEmpty)
            _emptyPhotoBox()
          else
            _photoGrid(),
        ],
      ),
    );
  }

  Widget _buildPreferencesStep() {
    const options = [
      ('geo', Icons.place_rounded, 'Рядом', 'Люди поблизости'),
      ('age', Icons.cake_rounded, 'Возраст', 'Близкий по возрасту'),
      ('music', Icons.music_note_rounded, 'Музыка', 'Общий вкус в музыке'),
      ('activity', Icons.bolt_rounded, 'Активность', 'Кто часто онлайн'),
      ('verify', Icons.verified_rounded, 'Верификация',
          'Подтверждённые анкеты'),
      ('complete', Icons.badge_rounded, 'Анкета',
          'Заполненные профили'),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(3, 'Что для вас важно?',
              'Выберите, что важнее при подборе — алгоритм учтёт это сразу'),
          const SizedBox(height: 24),
          ...options.map((o) {
            final selected = _importance.contains(o.$1);
            final scheme = Theme.of(context).colorScheme;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() {
                  if (selected) {
                    _importance.remove(o.$1);
                  } else {
                    _importance.add(o.$1);
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary.withOpacity(0.10)
                        : scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? scheme.primary
                          : scheme.onSurface.withOpacity(0.12),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(o.$2,
                          size: 22,
                          color: selected
                              ? scheme.primary
                              : scheme.onSurface.withOpacity(0.6)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.$3,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                            Text(o.$4,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: scheme.onSurface
                                        .withOpacity(0.5))),
                          ],
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: selected
                            ? scheme.primary
                            : scheme.onSurface.withOpacity(0.25),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Text(
            'Можно ничего не выбирать — тогда алгоритм быстро подстроится '
            'под ваши свайпы.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
        ),
      ),
    );
  }

  Widget _genderChip(String label, IconData icon, Gender gender) {
    final selected = _selectedGender == gender;
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = gender),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withOpacity(0.1)
              : scheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? scheme.primary : Theme.of(context).dividerColor,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                size: 22,
                color: selected
                    ? scheme.primary
                    : scheme.onSurface.withOpacity(0.5)),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected
                    ? scheme.primary
                    : scheme.onSurface.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverPicker() {
    return GestureDetector(
      onTap: _pickCoverImage,
      child: Container(
        height: 160,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
          image: _coverImage != null
              ? DecorationImage(
                  image: kIsWeb
                      ? MemoryImage(_coverImage as Uint8List)
                      : FileImage(_coverImage as File) as ImageProvider,
                  fit: BoxFit.cover,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: _coverImage == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_outlined,
                      size: 28,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.5)),
                  const SizedBox(height: 6),
                  Text(
                    'Добавить обложку',
                    style: TextStyle(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.7),
                      fontSize: 14,
                    ),
                  ),
                ],
              )
            : null,
      ),
    );
  }

  Widget _emptyPhotoBox() {
    return Container(
      height: 160,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      alignment: Alignment.center,
      child: Text(
        'Нажмите «Добавить», чтобы выбрать фото',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
        ),
      ),
    );
  }

  Widget _photoGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _selectedPhotos.length,
      itemBuilder: (_, i) {
        final photo = _selectedPhotos[i];
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: kIsWeb
                  ? Image.memory(photo as Uint8List, fit: BoxFit.cover)
                  : Image.file(photo as File, fit: BoxFit.cover),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () =>
                    setState(() => _selectedPhotos.removeAt(i)),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close,
                      color: Colors.white, size: 14),
                ),
              ),
            ),
            if (i == 0)
              Positioned(
                bottom: 4,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Аватар',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBottomBar() {
    final isLast = _currentStep == _totalSteps - 1;
    return Container(
      padding: EdgeInsets.fromLTRB(
        24, 12, 24,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border:
            Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
        child: Row(
          children: [
            if (_currentStep > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isLoading ? null : () => _goTo(_currentStep - 1),
                  child: const Text('Назад'),
                ),
              ),
            if (_currentStep > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        if (isLast) {
                          _saveProfile();
                        } else {
                          if (_currentStep == 0 &&
                              !_formKey.currentState!.validate()) {
                            return;
                          }
                          _goTo(_currentStep + 1);
                        }
                      },
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(isLast ? 'Завершить' : 'Далее'),
              ),
            ),
          ],
        ),
    );
  }
}
