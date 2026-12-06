import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/location_service.dart';
import '../../widgets/maps/project_map.dart';

class LocationPickerScreen extends StatefulWidget {
  final LatLng? initialLocation;

  const LocationPickerScreen({super.key, this.initialLocation});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const Color _primary = Color(0xFF3157D5);
  static const Color _background = Color(0xFFF7F8FC);
  static const Color _muted = Color(0xFF687386);

  static const LatLng _defaultCenter = LatLng(23.6850, 90.3563);

  final MapController _mapController = MapController();

  LatLng? _selectedLocation;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _selectedLocation = widget.initialLocation;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _selectLocation(LatLng location) {
    setState(() {
      _selectedLocation = location;
    });
  }

  Future<void> _useCurrentLocation() async {
    if (_isLocating) {
      return;
    }

    setState(() {
      _isLocating = true;
    });

    try {
      final location = await LocationService.getCurrentLocation();

      if (!mounted) {
        return;
      }

      _selectLocation(location);

      _mapController.move(location, 16);
    } catch (error) {
      if (!mounted) {
        return;
      }

      final message = error is LocationServiceException
          ? error.message
          : 'Unable to retrieve your current location. '
                'You can select a location manually.';

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  void _confirmLocation() {
    final location = _selectedLocation;

    if (location == null) {
      return;
    }

    Navigator.pop(context, location);
  }

  @override
  Widget build(BuildContext context) {
    final selectedLocation = _selectedLocation;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('Select project location'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172033),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose a location',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172033),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tap anywhere on the map to place a marker, '
                'or use your current location.',
                style: TextStyle(color: _muted, fontSize: 14),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: ProjectMap(
                  initialCenter: widget.initialLocation ?? _defaultCenter,
                  selectedLocation: selectedLocation,
                  mapController: _mapController,
                  initialZoom: widget.initialLocation == null ? 7 : 15,
                  height: double.infinity,
                  onLocationSelected: _selectLocation,
                ),
              ),

              const SizedBox(height: 12),

              OutlinedButton.icon(
                onPressed: _isLocating ? null : _useCurrentLocation,
                icon: _isLocating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
                label: Text(
                  _isLocating
                      ? 'Finding your location...'
                      : 'Use current location',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primary,
                  minimumSize: const Size.fromHeight(48),
                ),
              ),

              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE9ECF2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_outlined, color: _primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: selectedLocation == null
                          ? const Text(
                              'No location selected',
                              style: TextStyle(color: _muted),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Selected location',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Latitude: '
                                  '${selectedLocation.latitude.toStringAsFixed(6)}',
                                ),
                                Text(
                                  'Longitude: '
                                  '${selectedLocation.longitude.toStringAsFixed(6)}',
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              FilledButton.icon(
                onPressed: selectedLocation == null || _isLocating
                    ? null
                    : _confirmLocation,
                icon: const Icon(Icons.check),
                label: const Text('Confirm location'),
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
