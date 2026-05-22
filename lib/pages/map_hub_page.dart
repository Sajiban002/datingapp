import 'package:dating_app/config/map_config.dart';
import 'package:dating_app/pages/map_page.dart';
import 'package:dating_app/pages/mapbox_map_page.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MapHubPage extends StatefulWidget {
  const MapHubPage({super.key});

  static const String _prefsKey = 'map_provider_choice';

  @override
  State<MapHubPage> createState() => _MapHubPageState();
}

class _MapHubPageState extends State<MapHubPage> {
  MapProvider? _provider;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(MapHubPage._prefsKey);
    final saved = raw == 'mapbox'
        ? MapProvider.mapbox
        : raw == 'google'
            ? MapProvider.google
            : null;
    if (!mounted) return;
    setState(() {
      _provider = saved;
      _loaded = true;
    });
  }

  Future<void> _choose(MapProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      MapHubPage._prefsKey,
      provider == MapProvider.mapbox ? 'mapbox' : 'google',
    );
    if (!mounted) return;
    setState(() => _provider = provider);
  }

  void _reset() {
    setState(() => _provider = null);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    switch (_provider) {
      case MapProvider.google:
        return _ProviderShell(
          onSwitch: _reset,
          child: const MapPage(),
        );
      case MapProvider.mapbox:
        return _ProviderShell(
          onSwitch: _reset,
          child: const MapboxMapPage(),
        );
      case null:
        return _ProviderChooser(onPick: _choose);
    }
  }
}

class _ProviderShell extends StatelessWidget {
  const _ProviderShell({required this.child, required this.onSwitch});
  final Widget child;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        child,
        Positioned(
          top: MediaQuery.of(context).padding.top + 12,
          right: 14,
          child: Material(
            color: scheme.surface,
            elevation: 4,
            shape: const CircleBorder(),
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSwitch,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(Icons.swap_horiz_rounded,
                    color: scheme.primary, size: 22),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProviderChooser extends StatelessWidget {
  const _ProviderChooser({required this.onPick});
  final ValueChanged<MapProvider> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: scheme.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.map_rounded,
                        color: scheme.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Карта знакомств',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Выберите движок карты',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _ProviderCard(
                title: 'Google Maps',
                subtitle: 'Привычная карта с детальной геоданными.',
                tag: 'Стабильно',
                accent: const Color(0xFF4285F4),
                accentSoft: const Color(0xFF4285F4).withOpacity(0.10),
                icon: Icons.map_rounded,
                isDark: isDark,
                features: const [
                  'Полная интерактивность',
                  'Точные дороги и метки',
                  'Темная тема в один тап',
                ],
                onTap: () => onPick(MapProvider.google),
              ),
              const SizedBox(height: 14),
              _ProviderCard(
                title: 'Mapbox',
                subtitle: 'Минималистичный дизайн и стильный темный режим.',
                tag: 'Стильно',
                accent: const Color(0xFFFF5A5F),
                accentSoft: const Color(0xFFFF5A5F).withOpacity(0.10),
                icon: Icons.public_rounded,
                isDark: isDark,
                features: const [
                  'Дизайн под темную тему',
                  'Кастомные стили карты',
                  'Лёгкая визуализация',
                ],
                onTap: () => onPick(MapProvider.mapbox),
              ),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'Можно сменить в любой момент',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurface.withOpacity(0.45),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.accent,
    required this.accentSoft,
    required this.icon,
    required this.isDark,
    required this.features,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String tag;
  final Color accent;
  final Color accentSoft;
  final IconData icon;
  final bool isDark;
  final List<String> features;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Theme.of(context).dividerColor),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.surface,
                accentSoft,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: accent, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurface.withOpacity(0.6),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...features.map(
                (f) => Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 15, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          f,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurface.withOpacity(0.82),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Открыть',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded,
                      color: accent, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
