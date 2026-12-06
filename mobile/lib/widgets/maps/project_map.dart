import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class ProjectMap extends StatelessWidget {
  final LatLng initialCenter;
  final LatLng? selectedLocation;
  final MapController? mapController;
  final ValueChanged<LatLng>? onLocationSelected;
  final double initialZoom;
  final double height;
  final bool interactive;

  const ProjectMap({
    super.key,
    required this.initialCenter,
    this.selectedLocation,
    this.mapController,
    this.onLocationSelected,
    this.initialZoom = 13,
    this.height = 240,
    this.interactive = true,
  });

  static const String _tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const String _applicationId = 'com.skillsync.skillsync';

  Future<void> _openAttribution() async {
    await launchUrl(
      Uri.parse('https://www.openstreetmap.org/copyright'),
      mode: LaunchMode.platformDefault,
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = selectedLocation;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: initialZoom,
                minZoom: 2,
                maxZoom: 19,
                interactionOptions: InteractionOptions(
                  flags: interactive
                      ? InteractiveFlag.all & ~InteractiveFlag.rotate
                      : InteractiveFlag.none,
                ),
                onTap: onLocationSelected == null
                    ? null
                    : (_, point) {
                        onLocationSelected!(point);
                      },
              ),
              children: [
                TileLayer(
                  urlTemplate: _tileUrl,
                  userAgentPackageName: _applicationId,
                  maxNativeZoom: 19,
                ),
                if (location != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: location,
                        width: 48,
                        height: 48,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          color: Color(0xFF3157D5),
                          size: 44,
                          shadows: [
                            Shadow(color: Colors.black26, blurRadius: 5),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            // Always-visible OpenStreetMap attribution.
            Positioned(
              bottom: 4,
              right: 4,
              child: Material(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(4),
                child: InkWell(
                  onTap: _openAttribution,
                  borderRadius: BorderRadius.circular(4),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Text(
                      '© OpenStreetMap contributors',
                      style: TextStyle(
                        color: Color(0xFF3157D5),
                        fontSize: 11,
                        decoration: TextDecoration.underline,
                      ),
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
}
