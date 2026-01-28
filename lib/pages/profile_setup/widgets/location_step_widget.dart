// lib/pages/profile_setup/widgets/location_step_widget.dart

import 'package:flutter/material.dart';
import 'package:dating_app/constants/colors.dart';
import 'package:dating_app/services/location_service.dart';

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
        
        _showSnackBar('✅ Местоположение определено: ${location.city}');
      }
    } on LocationException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
        _showSnackBar(e.message, isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Не удалось определить местоположение');
        _showSnackBar('Ошибка: $e', isError: true);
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
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepHeader(),
          const SizedBox(height: 32),
          
          // GPS карточка
          _buildGPSCard(),
          
          const SizedBox(height: 24),
          
          // Разделитель
          Row(
            children: [
              Expanded(child: Divider(color: Colors.grey[300])),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'или введите вручную',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
              Expanded(child: Divider(color: Colors.grey[300])),
            ],
          ),
          
          const SizedBox(height: 24),
          
          // Поле ввода города
          _buildCityTextField(),
          
          const SizedBox(height: 24),
          
          // Популярные города
          _buildPopularCities(),
        ],
      ),
    );
  }

  Widget _buildStepHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: hexToColor('#FF0D45').withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '3/4',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: hexToColor('#FF0D45'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Ваше местоположение',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Укажите где вы находитесь',
          style: TextStyle(
            fontSize: 16,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildGPSCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            hexToColor('#FF0D45').withOpacity(0.8),
            hexToColor('#99082A').withOpacity(0.9),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: hexToColor('#FF0D45').withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            _currentLocation != null ? Icons.location_on : Icons.my_location,
            size: 60,
            color: Colors.white,
          ),
          const SizedBox(height: 16),
          Text(
            _currentLocation?.city ?? 'Определить местоположение',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _currentLocation != null 
                ? _currentLocation!.formattedLocation
                : 'Используйте GPS для точного определения',
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.9),
            ),
            textAlign: TextAlign.center,
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _isLoadingLocation ? null : _getCurrentLocation,
            icon: _isLoadingLocation
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Icon(Icons.gps_fixed),
            label: Text(_isLoadingLocation ? 'Определяем...' : 'Определить местоположение'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: hexToColor('#FF0D45'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityTextField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Город',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _cityController,
          onChanged: widget.onCityChanged,
          decoration: InputDecoration(
            hintText: 'Например: Астана, Алматы, Шымкент...',
            hintStyle: TextStyle(color: Colors.grey[400]),
            prefixIcon: Icon(Icons.location_city, color: hexToColor('#FF0D45')),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: hexToColor('#FF0D45'), width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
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
    final cities = [
      'Астана',
      'Алматы',
      'Шымкент',
      'Караганда',
      'Актобе',
      'Тараз',
      'Павлодар',
      'Усть-Каменогорск',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Популярные города Казахстана',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.grey[800],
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
                setState(() {
                  _cityController.text = city;
                });
                widget.onCityChanged(city);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected 
                      ? hexToColor('#FF0D45').withOpacity(0.1)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected 
                        ? hexToColor('#FF0D45')
                        : Colors.grey[300]!,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Text(
                  city,
                  style: TextStyle(
                    color: isSelected 
                        ? hexToColor('#FF0D45')
                        : Colors.grey[700],
                    fontWeight: isSelected 
                        ? FontWeight.bold 
                        : FontWeight.normal,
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