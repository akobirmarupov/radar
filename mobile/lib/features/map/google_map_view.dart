import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

import 'map_provider.dart';

class GoogleMapView extends StatefulWidget {
  const GoogleMapView({
    super.key,
    required this.controller,
    required this.markers,
    required this.polyline,
    required this.circles,
    required this.initial,
    required this.initialZoom,
    this.onMarkerTap,
    this.onLongPress,
    this.showMyLocation = true,
  });

  final MapController controller;
  final List<MapMarkerData> markers;
  final List<GeoPoint> polyline;
  final List<MapCircleData> circles;
  final GeoPoint initial;
  final double initialZoom;
  final void Function(String id)? onMarkerTap;
  final void Function(GeoPoint p)? onLongPress;
  final bool showMyLocation;

  @override
  State<GoogleMapView> createState() => _GoogleMapViewState();
}

class _GoogleMapViewState extends State<GoogleMapView> {
  gm.GoogleMapController? _c;

  gm.LatLng _ll(GeoPoint p) => gm.LatLng(p.lat, p.lng);

  double _hue(Color c) => HSVColor.fromColor(c).hue;

  @override
  void initState() {
    super.initState();
    widget.controller.attach(
      move: (p, z) => _c?.animateCamera(gm.CameraUpdate.newLatLngZoom(_ll(p), z)),
      fit: (pts) {
        var s = pts.first.lat, n = pts.first.lat, w = pts.first.lng, e = pts.first.lng;
        for (final p in pts) {
          if (p.lat < s) s = p.lat;
          if (p.lat > n) n = p.lat;
          if (p.lng < w) w = p.lng;
          if (p.lng > e) e = p.lng;
        }
        _c?.animateCamera(gm.CameraUpdate.newLatLngBounds(
            gm.LatLngBounds(southwest: gm.LatLng(s, w), northeast: gm.LatLng(n, e)), 70));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final markers = widget.markers
        .where((m) => !m.isMe)
        .map((m) => gm.Marker(
              markerId: gm.MarkerId(m.id),
              position: _ll(m.point),
              icon: gm.BitmapDescriptor.defaultMarkerWithHue(_hue(m.color)),
              alpha: m.live ? 1 : 0.6,
              infoWindow: gm.InfoWindow(title: m.label),
              onTap: () => widget.onMarkerTap?.call(m.id),
            ))
        .toSet();
    final circles = widget.circles
        .map((c) => gm.Circle(
              circleId: gm.CircleId(c.id),
              center: _ll(c.center),
              radius: c.radiusM,
              fillColor: c.color.withValues(alpha: 0.15),
              strokeColor: c.color,
              strokeWidth: 2,
            ))
        .toSet();
    final polylines = widget.polyline.length < 2
        ? <gm.Polyline>{}
        : {
            gm.Polyline(
              polylineId: const gm.PolylineId('route'),
              points: widget.polyline.map(_ll).toList(),
              width: 5,
              color: Theme.of(context).colorScheme.primary,
            )
          };
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(target: _ll(widget.initial), zoom: widget.initialZoom),
      onMapCreated: (c) => _c = c,
      markers: markers,
      circles: circles,
      polylines: polylines,
      myLocationEnabled: widget.showMyLocation,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      onLongPress: widget.onLongPress == null ? null : (ll) => widget.onLongPress!(GeoPoint(ll.latitude, ll.longitude)),
    );
  }
}
