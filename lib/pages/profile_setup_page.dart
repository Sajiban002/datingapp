// lib/pages/profile_setup_page.dart

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/services/storage_service.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/pages/verification_pending_page.dart'; // ДОБАВЛЕНО
import 'package:dating_app/pages/profile_setup/widgets/location_step_widget.dart';

class ProfileSetupPage extends StatefulWidget {
  const ProfileSetupPage({super.key});

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends State<ProfileSetupPage> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _storageService = StorageService();
  final _imagePicker = ImagePicker();
  
  late TabController _tabController;
  int _currentStep = 0;
  bool _isLoading = false;
  
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _aboutController = TextEditingController();
  final _moodMessageController = TextEditingController();
  
  Gender? _selectedGender;
  
  final List<dynamic> _selectedPhotos = [];
  dynamic _coverImage;
  
  LocationData? _locationData;
  String? _city;
  
  MoodStatus? _currentMood;

  dynamic _verificationSelfie;
  dynamic _verificationDocument;
  bool _submitVerification = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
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
    _moodMessageController.dispose();
    super.dispose();
  }
  
  void _handleTabChange() {
    if (_tabController.indexIsChanging) {
      setState(() => _currentStep = _tabController.index);
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      
      if (doc.exists && mounted) {
        final data = doc.data();
        if (data?['name'] != null) {
          _nameController.text = data!['name'];
        }
      }
    }
  }

  Future<void> _pickPhotos() async {
    if (_selectedPhotos.length >= 6) {
      _showSnackBar('Максимум 6 фотографий', isError: true);
      return;
    }
    
    try {
      if (kIsWeb) {
        final XFile? image = await _imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1080,
          maxHeight: 1080,
          imageQuality: 85,
        );
        
        if (image != null) {
          final bytes = await image.readAsBytes();
          setState(() => _selectedPhotos.add(bytes));
        }
      } else {
        final List<XFile> images = await _imagePicker.pickMultiImage(
          maxWidth: 1080,
          maxHeight: 1080,
          imageQuality: 85,
        );
        
        if (images.isNotEmpty) {
          for (var image in images) {
            if (_selectedPhotos.length >= 6) break;
            setState(() => _selectedPhotos.add(File(image.path)));
          }
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе фото: $e', isError: true);
    }
  }

  Future<void> _pickCoverImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 720,
        imageQuality: 85,
      );
      
      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() => _coverImage = bytes);
        } else {
          setState(() => _coverImage = File(image.path));
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе обложки: $e', isError: true);
    }
  }

  Future<void> _pickVerificationSelfie() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      
      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() => _verificationSelfie = bytes);
        } else {
          setState(() => _verificationSelfie = File(image.path));
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе фото: $e', isError: true);
    }
  }

  Future<void> _pickVerificationDocument() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      
      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() => _verificationDocument = bytes);
        } else {
          setState(() => _verificationDocument = File(image.path));
        }
      }
    } catch (e) {
      _showSnackBar('Ошибка при выборе документа: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      _showSnackBar('Пожалуйста, заполните имя и возраст на первой вкладке', isError: true);
      _tabController.animateTo(0);
      setState(() => _currentStep = 0);
      return;
    }

    if (_selectedPhotos.isEmpty) {
      _showSnackBar('Добавьте хотя бы одно фото на второй вкладке', isError: true);
      _tabController.animateTo(1);
      setState(() => _currentStep = 1);
      return;
    }

    final String name = _nameController.text.trim();
    final int? age = int.tryParse(_ageController.text.trim());
    final String about = _aboutController.text.trim();
    final String moodMessage = _moodMessageController.text.trim();

    if (age == null || age < 18 || age > 100) {
      _showSnackBar('Возраст должен быть от 18 до 100', isError: true);
      _tabController.animateTo(0);
      setState(() => _currentStep = 0);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Пользователь не авторизован');

      // Загружаем все фотографии в Firebase Storage
      String? avatarUrl;
      String? coverImageUrl;
      List<String> uploadedPhotoUrls = [];

      _showSnackBar('Загрузка фотографий...');

      // Загружаем фото профиля
      List<Future<String?>> photoUploadFutures = _selectedPhotos
          .map((photo) => _storageService.uploadUserPhoto(user.uid, photo))
          .toList();

      final photoResults = await Future.wait(photoUploadFutures);
      uploadedPhotoUrls = photoResults.whereType<String>().toList();

      if (uploadedPhotoUrls.isEmpty && _selectedPhotos.isNotEmpty) {
        throw Exception('Не удалось загрузить ни одного фото');
      }
      
      if (uploadedPhotoUrls.isNotEmpty) {
        avatarUrl = uploadedPhotoUrls.first;
      }
      
      // Загружаем обложку
      if (_coverImage != null) {
        coverImageUrl = await _storageService.uploadCoverImage(user.uid, _coverImage!);
      }

      // ВАЖНО: Система верификации документов
      String? verificationSelfieUrl;
      String? verificationDocumentUrl;
      
      if (_submitVerification && (_verificationSelfie != null || _verificationDocument != null)) {
        _showSnackBar('Загрузка документов верификации...');
        
        if (_verificationSelfie != null) {
          verificationSelfieUrl = await _storageService.uploadVerificationDocument(
            user.uid, 
            _verificationSelfie!, 
            'selfie'
          );
        }
        
        if (_verificationDocument != null) {
          verificationDocumentUrl = await _storageService.uploadVerificationDocument(
            user.uid, 
            _verificationDocument!, 
            'document'
          );
        }
      }

      final userData = <String, dynamic>{
        'name': name,
        'age': age,
        'gender': _selectedGender?.toString().split('.').last ?? 'other',
        'about': about.isNotEmpty ? about : null,
        'avatarUrl': avatarUrl,
        'coverImageUrl': coverImageUrl,
        'photoAlbum': uploadedPhotoUrls,
        'isProfileComplete': true,
        'createdAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
        'isOnline': true,
        'interests': [],
        'hobbies': [],
        'lookingFor': 'friendship',
        'relationshipStatus': 'single',
        'education': null,
        'work': null,
        'height': null,
        'languages': ['Русский'],
        'smoker': null,
        'drinker': null,
        'pets': null,
        'children': null,
        'zodiacSign': null,
        'privacySettings': {
          'showAge': true,
          'showLocation': true,
          'showOnlineStatus': true,
          'allowMessages': true,
        },
        'profileViews': 0,
        'likesReceived': 0,
        'matchesCount': 0,
        
        // Поля верификации
        'isVerified': false,
        'verificationStatus': _submitVerification ? 'pending' : 'notSubmitted',
      };

      if (_currentMood != null) {
        userData['currentMood'] = _currentMood!.toString().split('.').last;
      }
      
      if (moodMessage.isNotEmpty) {
        userData['moodMessage'] = moodMessage;
      }

      if (_locationData != null) {
        userData['location'] = GeoPoint(_locationData!.latitude, _locationData!.longitude);
        userData['city'] = _locationData!.city;
        userData['country'] = _locationData!.country;
        userData['formattedLocation'] = _locationData!.formattedLocation;
      } else if (_city != null && _city!.isNotEmpty) {
        userData['city'] = _city;
        userData['country'] = 'Казахстан';
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(userData, SetOptions(merge: true));

      // Создаем запрос на верификацию если пользователь загрузил документы
      if (_submitVerification && (verificationSelfieUrl != null || verificationDocumentUrl != null)) {
        await FirebaseFirestore.instance
            .collection('verification_requests')
            .doc(user.uid)
            .set({
          'userId': user.uid,
          'selfieUrl': verificationSelfieUrl,
          'documentUrl': verificationDocumentUrl,
          'status': 'pending',
          'submittedAt': FieldValue.serverTimestamp(),
          'reviewedAt': null,
          'reviewedBy': null,
          'reviewNotes': null,
        });
      }

      if (mounted) {
        _showSnackBar('✅ Профиль успешно создан!');
        await Future.delayed(const Duration(milliseconds: 500));
        
        // ИСПРАВЛЕНО: Проверяем, отправил ли пользователь верификацию
        if (_submitVerification && (verificationSelfieUrl != null || verificationDocumentUrl != null)) {
          // Если отправил верификацию - идем на экран ожидания
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const VerificationPendingPage()),
            (route) => false,
          );
        } else {
          // Если НЕ отправил верификацию - идем сразу в приложение
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const MainNavigationPage()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Ошибка сохранения профиля: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Настройка профиля', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_currentStep + 1) / 5,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(hexToColor('#FF0D45')),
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
            LocationStepWidget(
              onLocationChanged: (location) => setState(() => _locationData = location),
              onCityChanged: (city) => setState(() => _city = city),
              initialCity: _city,
              initialLocation: _locationData,
            ),
            _buildMoodStep(),
            _buildVerificationStep(),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  // Остальные методы остаются БЕЗ ИЗМЕНЕНИЙ
  // _buildBasicInfoStep, _buildPhotosStep, _buildMoodStep, _buildVerificationStep
  // _buildStepHeader, _buildTextField, _buildGenderCard, _buildBottomBar
  // (копируйте их из вашего оригинального файла)

  Widget _buildBasicInfoStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader('1/5', 'Основная информация', 'Расскажите о себе'),
          const SizedBox(height: 32),
          _buildTextField(
            label: 'Имя',
            icon: Icons.person_outline,
            controller: _nameController,
            validator: (val) => val?.trim().isEmpty ?? true ? 'Введите имя' : null,
          ),
          const SizedBox(height: 20),
          _buildTextField(
            label: 'Возраст',
            icon: Icons.cake_outlined,
            controller: _ageController,
            keyboardType: TextInputType.number,
            validator: (val) {
              if (val?.trim().isEmpty ?? true) return 'Введите возраст';
              final age = int.tryParse(val!.trim());
              if (age == null || age < 18 || age > 100) {
                return 'Возраст должен быть от 18 до 100';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          Text('Пол', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildGenderCard('Мужской', Icons.male, Gender.male, Colors.blue)),
              const SizedBox(width: 12),
              Expanded(child: _buildGenderCard('Женский', Icons.female, Gender.female, Colors.pink)),
              const SizedBox(width: 12),
              Expanded(child: _buildGenderCard('Другое', Icons.transgender, Gender.other, Colors.purple)),
            ],
          ),
          const SizedBox(height: 20),
          _buildTextField(
            label: 'О себе',
            icon: Icons.info_outline,
            controller: _aboutController,
            maxLines: 4,
            hint: 'Расскажите немного о себе, ваших интересах и хобби...',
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
          _buildStepHeader('2/5', 'Ваши фотографии', 'Добавьте до 6 фотографий'),
          const SizedBox(height: 32),
          Text('Обложка профиля', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickCoverImage,
            child: Container(
              height: 180,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(16),
                image: _coverImage != null
                    ? DecorationImage(
                          image: kIsWeb
                              ? MemoryImage(_coverImage as Uint8List)
                              : FileImage(_coverImage as File) as ImageProvider,
                          fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: _coverImage == null
                    ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add_photo_alternate, size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 8),
                          Text('Добавить обложку', style: TextStyle(color: Colors.grey[600])),
                      ]))
                    : Stack(children: [
                          Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.edit, color: Colors.white, size: 20),
                              )),
                      ]),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Фотографии (${_selectedPhotos.length}/6)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
              if (_selectedPhotos.length < 6)
                TextButton.icon(
                  onPressed: _pickPhotos,
                  icon: const Icon(Icons.add_a_photo),
                  label: const Text('Добавить'),
                  style: TextButton.styleFrom(foregroundColor: hexToColor('#FF0D45')),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_selectedPhotos.isEmpty)
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[300]!, width: 2, style: BorderStyle.solid),
              ),
              child: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.photo_library_outlined, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text('Нажмите "Добавить", чтобы выбрать фото', style: TextStyle(color: Colors.grey[600], fontSize: 16)),
              ])),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 12, mainAxisSpacing: 12),
              itemCount: _selectedPhotos.length,
              itemBuilder: (context, index) {
                final photo = _selectedPhotos[index];
                return Stack(children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        image: DecorationImage(
                          image: kIsWeb
                              ? MemoryImage(photo as Uint8List)
                              : FileImage(photo as File) as ImageProvider,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedPhotos.removeAt(index)),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close, color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                    if (index == 0)
                      Positioned(
                        bottom: 4,
                        left: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: hexToColor('#FF0D45'), borderRadius: BorderRadius.circular(8)),
                          child: const Text('Аватар', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ),
                ]);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildMoodStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader('4/5', 'Ваше настроение', 'Как вы себя чувствуете?'),
          const SizedBox(height: 32),
          Text('Выберите настроение (необязательно)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: MoodStatus.values.map((mood) {
              final isSelected = _currentMood == mood;
              return GestureDetector(
                onTap: () => setState(() => _currentMood = mood),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected ? hexToColor('#FF0D45') : Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(color: isSelected ? hexToColor('#FF0D45') : Colors.grey[300]!, width: 2),
                    boxShadow: isSelected ? [BoxShadow(color: hexToColor('#FF0D45').withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))] : [],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(mood.emoji, style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Text(mood.name, style: TextStyle(color: isSelected ? Colors.white : Colors.black87, fontWeight: FontWeight.w600)),
                  ]),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          _buildTextField(
            label: 'Сообщение о настроении (необязательно)',
            icon: Icons.message_outlined,
            controller: _moodMessageController,
            maxLines: 3,
            hint: 'Поделитесь своими мыслями...',
          ),
          const SizedBox(height: 32),
          if (_currentMood != null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: hexToColor('#FF0D45').withOpacity(0.1), shape: BoxShape.circle),
                    child: Text(_currentMood!.emoji, style: const TextStyle(fontSize: 32)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Ваше настроение', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                        const SizedBox(height: 4),
                        Text(_currentMood!.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        if (_moodMessageController.text.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _moodMessageController.text,
                            style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                    ]),
                  ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _buildVerificationStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader('5/5', 'Верификация (необязательно)', 'Подтвердите свою личность'),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user, color: Colors.blue[700], size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '✨ Преимущества верификации:',
                        style: TextStyle(color: Colors.blue[900], fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '• Значок верификации в профиле\n• Повышенное доверие пользователей\n• Приоритет в поиске\n• Можно пропустить и пройти позже',
                        style: TextStyle(color: Colors.blue[800], fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          
          Text('Фото вашего лица', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
          const SizedBox(height: 8),
          Text('Сделайте селфи для подтверждения личности', style: TextStyle(fontSize: 14, color: Colors.grey[600])),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickVerificationSelfie,
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(16),
                image: _verificationSelfie != null
                    ? DecorationImage(
                          image: kIsWeb
                              ? MemoryImage(_verificationSelfie as Uint8List)
                              : FileImage(_verificationSelfie as File) as ImageProvider,
                          fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: _verificationSelfie == null
                    ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.camera_alt, size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 8),
                          Text('Сделать селфи', style: TextStyle(color: Colors.grey[600])),
                      ]))
                    : Stack(children: [
                          Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.edit, color: Colors.white, size: 20),
                              )),
                      ]),
            ),
          ),
          const SizedBox(height: 24),
          
          Text('Документ удостоверяющий личность', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
          const SizedBox(height: 8),
          Text('Паспорт или свидетельство о рождении', style: TextStyle(fontSize: 14, color: Colors.grey[600])),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickVerificationDocument,
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(16),
                image: _verificationDocument != null
                    ? DecorationImage(
                          image: kIsWeb
                              ? MemoryImage(_verificationDocument as Uint8List)
                              : FileImage(_verificationDocument as File) as ImageProvider,
                          fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: _verificationDocument == null
                    ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.badge_outlined, size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 8),
                          Text('Загрузить документ', style: TextStyle(color: Colors.grey[600])),
                      ]))
                    : Stack(children: [
                          Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.edit, color: Colors.white, size: 20),
                              )),
                      ]),
            ),
          ),
          const SizedBox(height: 24),
          
          if (_verificationSelfie != null || _verificationDocument != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green[200]!),
              ),
              child: CheckboxListTile(
                value: _submitVerification,
                onChanged: (value) => setState(() => _submitVerification = value ?? false),
                title: const Text(
                  'Отправить на проверку модератору',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Ваши документы будут проверены администратором вручную. Результат придет в течение 24 часов.',
                  style: TextStyle(fontSize: 12),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: hexToColor('#FF0D45'),
              ),
            ),
          
          const SizedBox(height: 16),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_outline, color: Colors.orange[700], size: 20),
                    const SizedBox(width: 8),
                    Text('Конфиденциальность', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange[900])),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Ваши документы будут проверены администратором вручную и никогда не будут опубликованы или переданы третьим лицам.',
                  style: TextStyle(color: Colors.orange[900], fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepHeader(String step, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: hexToColor('#FF0D45').withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
          child: Text(step, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: hexToColor('#FF0D45'))),
        ),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87)),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 16, color: Colors.grey[600])),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required IconData icon,
    TextEditingController? controller,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    String? hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[800])),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey[400]),
            prefixIcon: Icon(icon, color: hexToColor('#FF0D45')),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey[300]!)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: hexToColor('#FF0D45'), width: 2)),
            errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.red)),
            focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.red, width: 2)),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderCard(String label, IconData icon, Gender gender, Color color) {
    final isSelected = _selectedGender == gender;
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = gender),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? color : Colors.grey[300]!, width: isSelected ? 2 : 1),
        ),
        child: Column(children: [
            Icon(icon, size: 32, color: isSelected ? color : Colors.grey[400]),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: isSelected ? color : Colors.grey[600]),
                textAlign: TextAlign.center,
              ),
            ),
        ]),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))]),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _isLoading ? null : () {
                  setState(() => _currentStep--);
                  _tabController.animateTo(_currentStep);
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: BorderSide(color: hexToColor('#FF0D45')),
                ),
                child: Text('Назад', style: TextStyle(color: hexToColor('#FF0D45'), fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: 16),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _isLoading ? null : () {
                      if (_currentStep < 4) {
                        if (_currentStep == 0) {
                          if (!_formKey.currentState!.validate()) {
                            _showSnackBar('Пожалуйста, заполните имя и возраст', isError: true);
                            return;
                          }
                        } else if (_currentStep == 1) {
                          if (_selectedPhotos.isEmpty) {
                            _showSnackBar('Добавьте хотя бы одно фото', isError: true);
                            return;
                          }
                        }
                        setState(() => _currentStep++);
                        _tabController.animateTo(_currentStep);
                      } else {
                        _saveProfile();
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: hexToColor('#FF0D45'),
                disabledBackgroundColor: hexToColor('#FF0D45').withOpacity(0.6),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
              child: _isLoading
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)))
                  : Text(_currentStep < 4 ? 'Далее' : 'Завершить', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}