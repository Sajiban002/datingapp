import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/models/user_model.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;

class UserInfoPage extends StatefulWidget {
  const UserInfoPage({Key? key, required this.user}) : super(key: key);
  final UserModel user;

  @override
  State<UserInfoPage> createState() => _UserInfoPageState();
}

class _UserInfoPageState extends State<UserInfoPage> with TickerProviderStateMixin {
  late AnimationController _moodAnimationController;
  late Animation<double> _moodScaleAnimation;
  late AnimationController _slideController;
  
  int _currentPhotoIndex = 0;

  @override
  void initState() {
    super.initState();
    
    _moodAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    
    _moodScaleAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _moodAnimationController, curve: Curves.easeInOut),
    );

    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    )..forward();
  }

  @override
  void dispose() {
    _moodAnimationController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  Color _getMoodColor() {
    switch (widget.user.currentMood) {
      case MoodStatus.happy:
        return ColorConstants.brightGreen;
      case MoodStatus.sad:
        return ColorConstants.brightBlue;
      case MoodStatus.angry:
        return ColorConstants.favorite;
      case MoodStatus.flirty:
        return ColorConstants.brightPink;
      case MoodStatus.excited:
        return ColorConstants.star;
      default:
        return ColorConstants.brightGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.9),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                ),
              ],
            ),
            child: IconButton(
              icon: Icon(Icons.arrow_back_ios_new, color: ColorConstants.secondary),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: IconButton(
                icon: Icon(Icons.more_vert, color: ColorConstants.secondary),
                onPressed: () {},
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    Container(
                      height: MediaQuery.of(context).size.height * 0.5,
                      decoration: BoxDecoration(
                        // ИЗМЕНЕНИЕ ЗДЕСЬ
                        image: widget.user.coverImageUrl != null
                            ? DecorationImage(
                                image: NetworkImage(widget.user.coverImageUrl!),
                                fit: BoxFit.cover,
                              )
                            : null,
                        // И ИЗМЕНЕНИЕ ЗДЕСЬ
                        gradient: widget.user.coverImageUrl == null
                            ? LinearGradient(
                                colors: [
                                  ColorConstants.favorite,
                                  ColorConstants.star,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.7),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 100,
                      right: 20,
                      child: _buildMoodIndicator(),
                    ),
                  ],
                ),
              ),

              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -30),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(30),
                        topRight: Radius.circular(30),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          widget.user.nameAndAge,
                                          style: TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.bold,
                                            color: ColorConstants.secondary,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (widget.user.isOnline)
                                          Container(
                                            width: 12,
                                            height: 12,
                                            decoration: BoxDecoration(
                                              color: ColorConstants.active,
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 2),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    if (widget.user.city != null)
                                      Row(
                                        children: [
                                          Icon(Icons.location_on, 
                                            size: 16, 
                                            color: ColorConstants.favorite,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            widget.user.city!,
                                            style: TextStyle(
                                              color: Colors.grey[600],
                                              fontSize: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 24),

                          if (widget.user.about != null) ...[
                            _buildSectionTitle('💬 О себе'),
                            const SizedBox(height: 12),
                            Text(
                              widget.user.about!,
                              style: TextStyle(
                                color: ColorConstants.secondary,
                                fontSize: 16,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],

                          if (widget.user.photoAlbum != null && 
                              widget.user.photoAlbum!.isNotEmpty) ...[
                            _buildSectionTitle('📷 Фото'),
                            const SizedBox(height: 12),
                            _buildPhotoAlbum(),
                            const SizedBox(height: 24),
                          ],

                          const SizedBox(height: 80),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _buildActionButtons(),
          ),
        ],
      ),
    );
  }

  Widget _buildMoodIndicator() {
    if (widget.user.currentMood == null) return const SizedBox.shrink();

    return ScaleTransition(
      scale: _moodScaleAnimation,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _getMoodColor().withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.user.moodEmoji,
              style: const TextStyle(fontSize: 24),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.user.moodName,
                  style: TextStyle(
                    color: _getMoodColor(),
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (widget.user.moodMessage != null && 
                    widget.user.moodMessage!.isNotEmpty)
                  Text(
                    widget.user.moodMessage!,
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        color: ColorConstants.secondary,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildPhotoAlbum() {
    final photos = widget.user.photoAlbum!;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: photos.length > 9 ? 9 : photos.length,
      itemBuilder: (context, index) {
        return GestureDetector(
          onTap: () {
            _showPhotoViewer(context, photos, index);
          },
          child: Hero(
            tag: 'photo_$index',
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  photos[index],
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      color: Colors.grey[200],
                      child: Center(
                        child: CircularProgressIndicator(
                          value: progress.expectedTotalBytes != null
                              ? progress.cumulativeBytesLoaded / 
                                progress.expectedTotalBytes!
                              : null,
                          color: ColorConstants.favorite,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showPhotoViewer(BuildContext context, List<String> photos, int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: PageView.builder(
            itemCount: photos.length,
            controller: PageController(initialPage: initialIndex),
            itemBuilder: (context, index) {
              return Hero(
                tag: 'photo_$index',
                child: InteractiveViewer(
                  child: Center(
                    child: Image.network(
                      photos[index],
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white,
            Colors.white,
            Colors.white.withOpacity(0.9),
            Colors.white.withOpacity(0),
          ],
        ),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildActionButton(
              icon: Icons.close,
              color: ColorConstants.close,
              size: 64,
              onTap: () => Navigator.pop(context),
            ),
            _buildActionButton(
              icon: Icons.star,
              color: ColorConstants.star,
              size: 56,
              onTap: () {
                _showSnackBar('Супер лайк! ⭐');
              },
            ),
            _buildActionButton(
              icon: Icons.favorite,
              color: ColorConstants.favorite,
              size: 64,
              onTap: () {
                _showSnackBar('Лайк! ❤️');
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required double size,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      ),
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: ColorConstants.secondary,
      ),
    );
  }
}