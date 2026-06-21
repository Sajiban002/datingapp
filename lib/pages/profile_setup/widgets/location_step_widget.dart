
import 'package:flutter/material.dart';
import 'package:dating_app/services/location_service.dart';
import 'package:dating_app/theme/app_colors.dart';

class LocationStepWidget extends StatefulWidget {
  final Function(LocationData?) onLocationChanged;
  final Function(String) onCityChanged;
  final String? initialCity;
  final LocationData? initialLocation;

  const LocationStepWidget({
    super.key,
    required this.onLocationChanged,
    required this.onCityChanged,
    this.initialCity,
    this.initialLocation,
  });

  @override
  State<LocationStepWidget> createState() => _LocationStepWidgetState();
}

class _LocationStepWidgetState extends State<LocationStepWidget> {
  final _locationService = LocationService();
  final _cityController = TextEditingController();

  bool _isLoadingLocation = false;
  LocationData? _currentLocation;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _currentLocation = widget.initialLocation;
    _cityController.text = widget.initialCity ?? '';
  }

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    setState(() {
      _isLoadingLocation = true;
      _errorMessage = null;
    });

    try {
      final location = await _locationService.getCurrentLocation();

      if (location != null && mounted) {
        setState(() {
          _currentLocation = location;
          _cityController.text = location.city;
        });

        widget.onLocationChanged(location);
        widget.onCityChanged(location.city);

        _showSnackBar('Местоположение определено: ${location.city}');
      }
    } on LocationException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
        _showSnackBar(e.message, isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Не удалось определить местоположение');
        _showSnackBar('Не удалось определить местоположение', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(),
          const SizedBox(height: 28),
          _buildGPSCard(),
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'или введите вручную',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurface.withOpacity(0.5),
                  ),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 24),
          _buildCityTextField(),
          const SizedBox(height: 24),
          _buildPopularCities(),
        ],
      ),
    );
  }

  Widget _buildStepHeader() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '3/3',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Ваше местоположение',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Укажите, где вы находитесь',
          style: TextStyle(
            fontSize: 15,
            color: scheme.onSurface.withOpacity(0.55),
          ),
        ),
      ],
    );
  }

  Widget _buildGPSCard() {
    final scheme = Theme.of(context).colorScheme;
    final hasLocation = _currentLocation != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasLocation ? Icons.location_on_rounded : Icons.my_location_rounded,
              size: 30,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _currentLocation?.city ?? 'Определить местоположение',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            hasLocation
                ? _currentLocation!.formattedLocation
                : 'Используйте GPS для точного определения',
            style: TextStyle(
              fontSize: 14,
              color: scheme.onSurface.withOpacity(0.55),
            ),
            textAlign: TextAlign.center,
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _errorMessage!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isLoadingLocation ? null : _getCurrentLocation,
              icon: _isLoadingLocation
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.gps_fixed_rounded, size: 20),
              label: Text(
                  _isLoadingLocation ? 'Определяем…' : 'Определить автоматически'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityTextField() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Город',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _cityController,
          onChanged: widget.onCityChanged,
          decoration: InputDecoration(
            hintText: 'Например: Астана, Алматы, Шымкент…',
            prefixIcon: Icon(Icons.location_city_rounded,
                size: 20, color: scheme.onSurface.withOpacity(0.4)),
          ),
          validator: (val) {
            if (val?.isEmpty ?? true) return 'Введите название города';
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildPopularCities() {
    final scheme = Theme.of(context).colorScheme;
    final cities = [
      'Астана',
      'Алматы',
      'Шымкент',
      'Караганда',
      'Актобе',
      'Тараз',
      'Павлодар',
      'Усть-Каменогорск',
      'Атырау',
      'Актау',
      'Семей',
      'Костанай',
      'Кызылорда',
      'Уральск',
      'Петропавловск',
      'Талдыкорган',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Популярные города',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: cities.map((city) {
            final isSelected = _cityController.text == city;
            return GestureDetector(
              onTap: () {
                setState(() => _cityController.text = city);
                widget.onCityChanged(city);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? scheme.primary.withOpacity(0.1)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? scheme.primary
                        : Theme.of(context).dividerColor,
                  ),
                ),
                child: Text(
                  city,
                  style: TextStyle(
                    fontSize: 14,
                    color: isSelected
                        ? scheme.primary
                        : scheme.onSurface.withOpacity(0.75),
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
