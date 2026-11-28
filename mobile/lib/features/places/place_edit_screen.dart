import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../map/map_provider.dart';
import 'places_screen.dart';

/// Joy yaratish: markaz (xaritada uzoq bosish) + radius 50–2000 m + har bir do'st uchun bildirishnoma.
class PlaceEditScreen extends ConsumerStatefulWidget {
  const PlaceEditScreen({super.key, this.place});
  final Place? place;

  @override
  ConsumerState<PlaceEditScreen> createState() => _PlaceEditScreenState();
}

class _PlaceEditScreenState extends ConsumerState<PlaceEditScreen> {
  final _map = MapController();
  late final TextEditingController _name = TextEditingController(text: widget.place?.name ?? '');
  late String _icon = widget.place?.icon ?? 'home';
  late double _radius = (widget.place?.radiusM ?? 150).toDouble();
  GeoPoint? _center;
  late final Map<String, PlaceAlert> _alerts = {for (final a in widget.place?.alerts ?? []) a.userId: a};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.place;
    if (p != null) {
      _center = GeoPoint(p.lat, p.lng);
    } else {
      _useMyLocation();
    }
  }

  Future<void> _useMyLocation() async {
    try {
      final pos = await Geolocator.getLastKnownPosition() ?? await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() => _center = GeoPoint(pos.latitude, pos.longitude));
      _map.moveTo(_center!, 16);
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_center == null || _name.text.trim().isEmpty) {
      showInfo(context, tr('place_fill'));
      return;
    }
    setState(() => _saving = true);
    final body = {
      'name': _name.text.trim(),
      'icon': _icon,
      'lat': _center!.lat,
      'lng': _center!.lng,
      'radius_m': _radius.round(),
      'alerts': _alerts.values.map((a) => a.toJson()).toList(),
    };
    try {
      await Api.call((d) => widget.place == null
          ? d.post('/places/', data: body)
          : d.patch('/places/${widget.place!.id}/', data: body));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(appSettingsProvider).mapProvider;
    final friends = (ref.watch(friendsProvider).valueOrNull ?? []).where((f) => f.isAccepted).toList();
    final color = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.place == null ? tr('add_place') : widget.place!.name),
        actions: [
          TextButton(onPressed: _saving ? null : _save, child: Text(tr('save'))),
        ],
      ),
      body: Column(children: [
        SizedBox(
          height: 280,
          child: Stack(children: [
            MapProviderView(
              provider: provider,
              controller: _map,
              initial: _center ?? const GeoPoint(41.3111, 69.2797),
              initialZoom: 15,
              circles: [if (_center != null) MapCircleData('c', _center!, _radius, color)],
              onLongPress: (p) => setState(() => _center = p),
            ),
            Positioned(
              left: 8,
              bottom: 8,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(tr('long_press_hint'), style: const TextStyle(fontSize: 12)),
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: FloatingActionButton.small(onPressed: _useMyLocation, child: const Icon(Icons.my_location)),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(controller: _name, decoration: InputDecoration(labelText: tr('place_name'), hintText: tr('place_hint'))),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final e in placeIcons.entries)
                ChoiceChip(
                  avatar: Icon(e.value, size: 18),
                  label: Text(tr('icon_${e.key}')),
                  selected: _icon == e.key,
                  onSelected: (_) => setState(() => _icon = e.key),
                ),
            ]),
            const SizedBox(height: 12),
            Text('${tr('radius')}: ${_radius.round()} m'),
            Slider(
              min: 50,
              max: 2000,
              divisions: 39,
              value: _radius,
              label: '${_radius.round()} m',
              onChanged: (v) => setState(() => _radius = v),
            ),
            const Divider(),
            Text(tr('notify_me_when'), style: Theme.of(context).textTheme.titleMedium),
            if (friends.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(tr('no_friends'))),
            for (final f in friends)
              Card(
                child: Column(children: [
                  CheckboxListTile(
                    secondary: UserAvatar(user: f.friend, radius: 18),
                    title: Text(f.friend.displayName),
                    subtitle: f.theyShare ? null : Text(tr('friend_not_sharing')),
                    value: _alerts.containsKey(f.friend.id),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _alerts[f.friend.id] = PlaceAlert(f.friend.id, true, true);
                      } else {
                        _alerts.remove(f.friend.id);
                      }
                    }),
                  ),
                  if (_alerts.containsKey(f.friend.id))
                    Row(children: [
                      const SizedBox(width: 16),
                      FilterChip(
                        label: Text(tr('on_enter')),
                        selected: _alerts[f.friend.id]!.onEnter,
                        onSelected: (v) => setState(() =>
                            _alerts[f.friend.id] = PlaceAlert(f.friend.id, v, _alerts[f.friend.id]!.onExit)),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(tr('on_exit')),
                        selected: _alerts[f.friend.id]!.onExit,
                        onSelected: (v) => setState(() =>
                            _alerts[f.friend.id] = PlaceAlert(f.friend.id, _alerts[f.friend.id]!.onEnter, v)),
                      ),
                    ]),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
