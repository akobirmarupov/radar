import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../map/map_provider.dart';

/// Marshrut tarixi: kun bo'yicha yo'l (polyline), 7/30 kun.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key, required this.user});
  final PublicUser user;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _map = MapController();
  DateTime _day = DateTime.now();
  List<HistoryPoint>? _points;
  bool _blurred = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _points = null;
      _error = null;
    });
    final from = DateTime(_day.year, _day.month, _day.day);
    final to = from.add(const Duration(days: 1));
    try {
      final r = await Api.call((d) => d.get('/location/${widget.user.id}/history/', queryParameters: {
            'from': from.toUtc().toIso8601String(),
            'to': to.toUtc().toIso8601String(),
          }));
      final pts = (r.data['points'] as List).map((e) => HistoryPoint.fromJson(Map<String, dynamic>.from(e))).toList();
      if (!mounted) return;
      setState(() {
        _points = pts;
        _blurred = r.data['blurred'] == true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _map.fitAll(pts.map((p) => GeoPoint(p.lat, p.lng)).toList()));
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).toString());
    }
  }

  double _distanceKm(List<HistoryPoint> pts) {
    var m = 0.0;
    for (var i = 1; i < pts.length; i++) {
      m += Geolocator.distanceBetween(pts[i - 1].lat, pts[i - 1].lng, pts[i].lat, pts[i].lng);
    }
    return m / 1000;
  }

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(appSettingsProvider).mapProvider;
    final pts = _points ?? [];
    final days = List.generate(7, (i) => DateTime.now().subtract(Duration(days: i)));
    return Scaffold(
      appBar: AppBar(title: Text('${widget.user.displayName} · ${tr('route_history')}')),
      body: Column(children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            children: [
              for (final d in days)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(d.day == DateTime.now().day ? tr('today') : '${d.day}.${d.month.toString().padLeft(2, '0')}'),
                    selected: d.day == _day.day && d.month == _day.month,
                    onSelected: (_) {
                      _day = d;
                      _load();
                    },
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.calendar_month, size: 18),
                label: Text(tr('pick_date')),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime.now().subtract(const Duration(days: 30)),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) {
                    _day = d;
                    _load();
                  }
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(children: [
            MapProviderView(
              provider: provider,
              controller: _map,
              polyline: pts.map((p) => GeoPoint(p.lat, p.lng)).toList(),
              markers: [
                if (pts.isNotEmpty)
                  MapMarkerData(
                    id: 'end',
                    point: GeoPoint(pts.last.lat, pts.last.lng),
                    label: hhmm(pts.last.ts),
                    initials: widget.user.initials,
                    color: widget.user.color,
                    live: true,
                  ),
              ],
              showMyLocation: false,
            ),
            if (_points == null && _error == null) const Center(child: CircularProgressIndicator()),
            if (_error != null || _blurred || (_points != null && pts.isEmpty))
              Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error ?? (_blurred ? tr('history_hidden_blur') : tr('no_history'))),
                  ),
                ),
              ),
          ]),
        ),
        if (pts.length > 1)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${hhmm(pts.first.ts)} – ${hhmm(pts.last.ts)} · ${_distanceKm(pts).toStringAsFixed(1)} km · ${pts.length} ${tr('points')}',
            ),
          ),
      ]),
    );
  }
}
