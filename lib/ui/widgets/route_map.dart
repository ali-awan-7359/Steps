import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/models.dart';

/// Draws a route on OpenStreetMap. With [follow] the map stays on the last
/// point; otherwise it frames the whole route.
class RouteMap extends StatefulWidget {
  const RouteMap({super.key, required this.segments, this.follow = false});

  final List<List<RoutePoint>> segments;
  final bool follow;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _map = MapController();
  bool _ready = false;
  RoutePoint? _shown;

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    final last = widget.segments.lastOrNull?.lastOrNull;
    if (!widget.follow || !_ready || last == null || last == _shown) return;
    _shown = last;
    // The controller may not be used while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _map.move(LatLng(last.lat, last.lng), _map.camera.zoom);
    });
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final lines = [
      for (final s in widget.segments)
        if (s.isNotEmpty) [for (final p in s) LatLng(p.lat, p.lng)],
    ];
    final all = [for (final l in lines) ...l];
    if (all.isEmpty) {
      return const Center(child: Text('Waiting for a GPS signal…'));
    }
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: all.last,
        initialZoom: 16.5,
        maxZoom: 19,
        initialCameraFit: widget.follow || all.length < 2
            ? null
            : CameraFit.coordinates(
                coordinates: all,
                padding: const EdgeInsets.all(32),
                maxZoom: 17,
              ),
        onMapReady: () => _ready = true,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.aliawan.steps',
          maxNativeZoom: 19,
        ),
        PolylineLayer(
          polylines: [
            for (final l in lines)
              Polyline(
                points: l,
                strokeWidth: 5,
                color: color,
                borderStrokeWidth: 2,
                borderColor: Colors.white,
              ),
          ],
        ),
        CircleLayer(
          circles: [
            CircleMarker(
              point: all.last,
              radius: 8,
              color: color,
              borderColor: Colors.white,
              borderStrokeWidth: 3,
            ),
          ],
        ),
        SimpleAttributionLayer(
          builder: (_) => const Text('© OpenStreetMap contributors'),
        ),
      ],
    );
  }
}
