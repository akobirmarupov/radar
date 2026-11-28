import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:latlong2/latlong.dart' show LatLng;

import 'map_provider.dart';

/// OpenStreetMap (API kalit talab qilmaydi) — sinov va zaxira provayder.
class OsmMapView extends StatefulWidget {
  const OsmMapView({
    super.key,
    required this.controller,
    required this.markers,
    required this.polyline,
    required this.circles,
    required this.initial,
    required this.initialZoom,
    this.onMarkerTap,
    this.onLongPress,
  });

  final MapController controller;
  final List<MapMarkerData> markers;
  final List<GeoPoint> polyline;
  final List<MapCircleData> circles;
  final GeoPoint initial;
  final double initialZoom;
  final void Function(String id)? onMarkerTap;
  final void Function(GeoPoint p)? onLongPress;

  @override
  State<OsmMapView> createState() => _OsmMapViewState();
}

class _OsmMapViewState extends State<OsmMapView> {
  final _c = fm.MapController();
  bool _ready = false;

  LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  @override
  void initState() {
    super.initState();
    widget.controller.attach(
      move: (p, z) {
        if (_ready) _c.move(_ll(p), z);
      },
      fit: (pts) {
        if (!_ready) return;
        _c.fitCamera(fm.CameraFit.bounds(
          bounds: fm.LatLngBounds.fromPoints(pts.map(_ll).toList()),
          padding: const EdgeInsets.all(70),
        ));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return fm.FlutterMap(
      mapController: _c,
      options: fm.MapOptions(
        initialCenter: _ll(widget.initial),
        initialZoom: widget.initialZoom,
        onMapReady: () => _ready = true,
        onLongPress: widget.onLongPress == null
            ? null
            : (_, ll) => widget.onLongPress!(GeoPoint(ll.latitude, ll.longitude)),
      ),
      children: [
        fm.TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'uz.livemap.radar',
          tileBuilder: dark ? fm.darkModeTileBuilder : null,
        ),
        if (widget.circles.isNotEmpty)
          fm.CircleLayer(
            circles: widget.circles
                .map((c) => fm.CircleMarker(
                      point: _ll(c.center),
                      radius: c.radiusM,
                      useRadiusInMeter: true,
                      color: c.color.withValues(alpha: 0.15),
                      borderColor: c.color,
                      borderStrokeWidth: 2,
                    ))
                .toList(),
          ),
        if (widget.polyline.length >= 2)
          fm.PolylineLayer(polylines: [
            fm.Polyline(
              points: widget.polyline.map(_ll).toList(),
              strokeWidth: 5,
              color: Theme.of(context).colorScheme.primary,
            ),
          ]),
        fm.MarkerLayer(
          markers: widget.markers
              .map((m) => fm.Marker(
                    point: _ll(m.point),
                    width: 56,
                    height: 64,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => widget.onMarkerTap?.call(m.id),
                      child: _AvatarPin(marker: m),
                    ),
                  ))
              .toList(),
        ),
        const fm.RichAttributionWidget(attributions: [fm.TextSourceAttribution('OpenStreetMap')]),
      ],
    );
  }
}

class _AvatarPin extends StatelessWidget {
  const _AvatarPin({required this.marker});
  final MapMarkerData marker;

  @override
  Widget build(BuildContext context) {
    final m = marker;
    return Opacity(
      opacity: m.live || m.isMe ? 1 : 0.65,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: m.color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
          ),
          alignment: Alignment.center,
          child: m.isMe
              ? const Icon(Icons.person, color: Colors.white)
              : Text(m.initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
        CustomPaint(size: const Size(12, 8), painter: _TrianglePainter(m.color)),
      ]),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  _TrianglePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrianglePainter old) => old.color != color;
}
