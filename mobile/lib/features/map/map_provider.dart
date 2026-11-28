import 'package:flutter/material.dart';

import 'google_map_view.dart';
import 'osm_map_view.dart';

/// Xarita provayderidan mustaqil koordinata.
class GeoPoint {
  final double lat;
  final double lng;
  const GeoPoint(this.lat, this.lng);
}

class MapMarkerData {
  final String id;
  final GeoPoint point;
  final String label;
  final String initials;
  final Color color;
  final bool live;
  final bool isMe;
  const MapMarkerData({
    required this.id,
    required this.point,
    required this.label,
    required this.initials,
    required this.color,
    this.live = false,
    this.isMe = false,
  });
}

class MapCircleData {
  final String id;
  final GeoPoint center;
  final double radiusM;
  final Color color;
  const MapCircleData(this.id, this.center, this.radiusM, this.color);
}

/// Xaritani boshqarish (kamera). Har bir provayder o'z implementatsiyasini ulaydi.
class MapController {
  void Function(GeoPoint p, double zoom)? _move;
  void Function(List<GeoPoint> pts)? _fit;

  void attach({
    required void Function(GeoPoint p, double zoom) move,
    required void Function(List<GeoPoint> pts) fit,
  }) {
    _move = move;
    _fit = fit;
  }

  void moveTo(GeoPoint p, [double zoom = 15]) => _move?.call(p, zoom);

  void fitAll(List<GeoPoint> pts) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      moveTo(pts.first, 15);
    } else {
      _fit?.call(pts);
    }
  }
}

/// Yagona MapProvider abstraksiyasi (TZ 3.4): google | osm (keyinchalik yandex).
class MapProviderView extends StatelessWidget {
  const MapProviderView({
    super.key,
    required this.provider,
    required this.controller,
    this.markers = const [],
    this.polyline = const [],
    this.circles = const [],
    this.initial = const GeoPoint(41.3111, 69.2797),
    this.initialZoom = 12,
    this.onMarkerTap,
    this.onLongPress,
    this.showMyLocation = true,
  });

  final String provider;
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
  Widget build(BuildContext context) {
    if (provider == 'google') {
      return GoogleMapView(
        controller: controller,
        markers: markers,
        polyline: polyline,
        circles: circles,
        initial: initial,
        initialZoom: initialZoom,
        onMarkerTap: onMarkerTap,
        onLongPress: onLongPress,
        showMyLocation: showMyLocation,
      );
    }
    return OsmMapView(
      controller: controller,
      markers: markers,
      polyline: polyline,
      circles: circles,
      initial: initial,
      initialZoom: initialZoom,
      onMarkerTap: onMarkerTap,
      onLongPress: onLongPress,
    );
  }
}
