// lib/pages/home_page.dart

import 'package:appinio_swiper/appinio_swiper.dart';
import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:dating_app/services/firestore_service.dart';
import 'package:dating_app/widgets/profile_card.dart'; // Предполагается, что этот виджет существует
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  final AppinioSwiperController _swiperController = AppinioSwiperController();

  StreamSubscription? _userSubscription;
  List<UserModel> _users = [];
  bool _isLoading = true;

  late AnimationController _buttonAnimationController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

List<UserModel> _getFakeUsers() {
  return [
    UserModel(
      uid: 'fake1',
      name: 'Алиса',
      age: 24,
      isProfileComplete: true,
      avatarUrl: 'assets/images/avatar1.jpg',
      city: 'Алматы',
    ),
    UserModel(
      uid: 'fake2',
      name: 'Максим',
      age: 28,
      isProfileComplete: true,
      avatarUrl: 'assets/images/avatar2.jpg', 
      city: 'Астана',
    ),
    UserModel(
      uid: 'fake3',
      name: 'Диана',
      age: 22,
      isProfileComplete: true,
      avatarUrl: 'assets/images/avatar3.jpg',
      city: 'Шымкент',
    ),
    UserModel(
      uid: 'fake4',
      name: 'Тимур',
      age: 31,
      isProfileComplete: true,
      avatarUrl: 'assets/images/avatar4.jpg', 
      city: 'Караганда',
    ),
    UserModel(
      uid: 'fake5',
      name: 'Карина',
      age: 26,
      isProfileComplete: true,
      avatarUrl: 'assets/images/avatar5.jpg', 
      city: 'Актау',
    ),
  ];
}

  @override
  void initState() {
    super.initState();
    _loadUsers();
 
    _buttonAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
      lowerBound: 0.0,
      upperBound: 0.1,
    )..addListener(() {
      setState(() {});
    });

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _slideController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeInOut,
    ));

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));

    _fadeController.forward();
    _slideController.forward();
  }

  @override
  void dispose() {
    _swiperController.dispose();
    _buttonAnimationController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _userSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    if (currentUserId == null) {
      if (mounted) {
        setState(() {
          _users = _getFakeUsers();
          _isLoading = false;
        });
      }
      return;
    }

    await _userSubscription?.cancel();

    _userSubscription = _firestoreService.getProfilesForSwipe(currentUserId).listen((users) {
      if (mounted) {
        setState(() {
          _users = users.isNotEmpty ? users : _getFakeUsers();
          _isLoading = false;
        });
      }
    }, onError: (error) {
      if (mounted) {
        setState(() {
          _users = _getFakeUsers();
          _isLoading = false;
        });
      }
    });
  }

  void _onSwipe(int previousIndex, int targetIndex, SwiperActivity activity) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || previousIndex >= _users.length) return;

    final swipedUser = _users[previousIndex];

    if (swipedUser.uid.startsWith('fake')) return;

    if (activity is Swipe) {
      bool isLiked = activity.direction == AxisDirection.right;

      if (isLiked) {
        await _firestoreService.sendLikeRequest(currentUser.uid, swipedUser.uid);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Запрос отправлен пользователю ${swipedUser.name}!'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 1),
            ),
          );
        }
      }

      _firestoreService.recordSwipe(currentUser.uid, swipedUser.uid, isLiked);
    }
  }

  Future<void> _showMatchAnimation(String currentUserId, UserModel matchedUser) async {
    final currentUserModel = await _firestoreService.getUserProfile(currentUserId);
    if (currentUserModel == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        Future.delayed(const Duration(milliseconds: 3500), () {
          if (mounted) {
            Navigator.of(context).pop();
          }
        });

        return MatchAnimationDialog(
            currentUser: currentUserModel,
            matchedUser: matchedUser
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColorConstants.lightGrey,
      body: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(seconds: 3),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  ColorConstants.lightGrey,
                  ColorConstants.favorite.withOpacity(0.05),
                  ColorConstants.star.withOpacity(0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _buildAnimatedAppBar(),
                Expanded(
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: SlideTransition(
                      position: _slideAnimation,
                      child: _buildBody(),
                    ),
                  ),
                ),
                _buildActionButtons(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedAppBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildAnimatedIconButton(
            Icons.person_outline,
                () {},
            delay: 0,
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 1000),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.scale(
                scale: value,
                child: ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [ColorConstants.favorite, ColorConstants.star],
                  ).createShader(bounds),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Spark',
                        style: GoogleFonts.poppins(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          _buildAnimatedIconButton(
            CupertinoIcons.chat_bubble_2_fill,
                () {},
            delay: 200,
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedIconButton(IconData icon, VoidCallback onPressed, {int delay = 0}) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 600 + delay),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  ColorConstants.favorite.withOpacity(0.1),
                  ColorConstants.star.withOpacity(0.1)
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: ColorConstants.favorite.withOpacity(0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(icon, color: ColorConstants.secondary, size: 24),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(seconds: 1),
              curve: Curves.easeInOut,
              builder: (context, value, child) {
                return Transform.rotate(
                  angle: value * 2 * 3.14159,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [ColorConstants.favorite, ColorConstants.star],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Ищем интересных людей...',
              style: GoogleFonts.poppins(
                fontSize: 16,
                color: ColorConstants.secondary.withOpacity(0.7),
              ),
            ),
          ],
        ),
      );
    }

    if (_users.isEmpty) {
      return Center(
        // Обернуто в SingleChildScrollView для избежания RenderFlex overflow
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOutBack,
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: value,
                      child: Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              ColorConstants.favorite.withOpacity(0.1),
                              ColorConstants.star.withOpacity(0.1),
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          CupertinoIcons.heart_slash_fill,
                          size: 60,
                          color: ColorConstants.favorite.withOpacity(0.7),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Новые анкеты закончились',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: ColorConstants.secondary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Вернитесь позже или измените\nнастройки поиска',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: Colors.grey[500],
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 32),
                ElevatedButton.icon(
                  onPressed: _loadUsers,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Обновить'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ColorConstants.favorite,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 24),
      child: AppinioSwiper(
        controller: _swiperController,
        cardCount: _users.length,
        onSwipeEnd: _onSwipe,
        cardBuilder: (context, index) {
          final user = _users[index];
          // Проверяем, является ли пользователь фейковым для правильной загрузки фото
          final isFakeUser = user.uid.startsWith('fake');
          // Предполагается, что ProfileCard теперь принимает isLocalImage
          return ProfileCard(user: user, isLocalImage: isFakeUser);
        },
      ),
    );
  }

  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 32.0, top: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildAnimatedActionButton(
            icon: Icons.close,
            color: ColorConstants.close,
            size: 64,
            onTap: () => _swiperController.swipeLeft(),
            delay: 0,
          ),
          _buildAnimatedActionButton(
            icon: Icons.star,
            color: ColorConstants.star,
            size: 56,
            onTap: () => _swiperController.swipeUp(),
            delay: 100,
          ),
          _buildAnimatedActionButton(
            icon: Icons.favorite,
            color: ColorConstants.favorite,
            size: 64,
            onTap: () => _swiperController.swipeRight(),
            delay: 200,
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedActionButton({
    required IconData icon,
    required Color color,
    required double size,
    required VoidCallback onTap,
    int delay = 0,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 600 + delay),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: GestureDetector(
            onTapDown: (_) => _buttonAnimationController.forward(),
            onTapUp: (_) {
              _buttonAnimationController.reverse();
              onTap();
            },
            onTapCancel: () => _buttonAnimationController.reverse(),
            child: Transform.scale(
              scale: 1 - _buttonAnimationController.value,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                      spreadRadius: 2,
                    ),
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: color, size: size * 0.55),
              ),
            ),
          ),
        );
      },
    );
  }
}


class MatchAnimationDialog extends StatefulWidget {
  final UserModel currentUser;
  final UserModel matchedUser;

  const MatchAnimationDialog({
    Key? key,
    required this.currentUser,
    required this.matchedUser
  }) : super(key: key);

  @override
  _MatchAnimationDialogState createState() => _MatchAnimationDialogState();
}

class _MatchAnimationDialogState extends State<MatchAnimationDialog> with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _heartController;
  late Animation<double> _scaleAnimation;
  late Animation<Offset> _slideAnimation1;
  late Animation<Offset> _slideAnimation2;
  late Animation<double> _heartBeatAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 800),
        vsync: this
    );

    _heartController = AnimationController(
        duration: const Duration(milliseconds: 1000),
        vsync: this
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: Curves.elasticOut)
    );

    _slideAnimation1 = Tween<Offset>(begin: const Offset(-2, 0), end: const Offset(-0.3, 0)).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack)
    );

    _slideAnimation2 = Tween<Offset>(begin: const Offset(2, 0), end: const Offset(0.3, 0)).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutBack)
    );

    _heartBeatAnimation = Tween<double>(begin: 1.0, end: 1.3).animate(
        CurvedAnimation(parent: _heartController, curve: Curves.easeInOut)
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _heartController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              ColorConstants.favorite.withOpacity(0.95),
              ColorConstants.star.withOpacity(0.95),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "It's a Match!",
                  style: GoogleFonts.lobster(
                      fontSize: 56,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Colors.black.withOpacity(0.3), blurRadius: 15)
                      ]
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 180,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SlideTransition(
                        position: _slideAnimation1,
                        child: _buildAvatar(widget.currentUser.mainPhoto),
                      ),
                      SlideTransition(
                        position: _slideAnimation2,
                        child: _buildAvatar(widget.matchedUser.mainPhoto),
                      ),
                      AnimatedBuilder(
                        animation: _heartBeatAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _heartBeatAnimation.value,
                            child: Icon(
                              Icons.favorite,
                              color: Colors.white,
                              size: 50,
                              shadows: [
                                Shadow(
                                  color: Colors.red.withOpacity(0.8),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Вы понравились друг другу!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${widget.matchedUser.name ?? "Пользователь"}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 40),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white.withOpacity(0.2),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16),
                        side: BorderSide(color: Colors.white.withOpacity(0.4), width: 2),
                      ),
                      child: const Text('Позже', style: TextStyle(fontSize: 16)),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        // Здесь можно добавить навигацию на экран чата
                      },
                      icon: const Icon(Icons.send_rounded),
                      label: const Text('Написать', style: TextStyle(fontSize: 16)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: ColorConstants.favorite,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(String? imageUrl) {
    // Улучшенная логика отображения аватара
    ImageProvider? imageProvider;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      if (imageUrl.startsWith('http')) {
        imageProvider = NetworkImage(imageUrl);
      } else if (imageUrl.startsWith('assets/')) {
        imageProvider = AssetImage(imageUrl);
      }
    }

    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: Colors.grey[300], // Фон для плейсхолдера
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 15, spreadRadius: 2)
        ],
        image: imageProvider != null
            ? DecorationImage(
          fit: BoxFit.cover,
          image: imageProvider,
        )
            : null,
      ),
      child: (imageProvider == null)
          ? Icon(Icons.person, size: 70, color: Colors.grey[500])
          : null,
    );
  }
}