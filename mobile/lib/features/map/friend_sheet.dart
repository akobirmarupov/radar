import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../history/history_screen.dart';
import '../screen/screen_view_screen.dart';
import 'map_provider.dart';

/// Do'st kartasi: manzil, tezlik, batareya, oxirgi yangilanish, «Yo'nalish olish».
class FriendSheet extends ConsumerStatefulWidget {
  const FriendSheet({super.key, required this.friendship, this.onLocate});
  final Friendship friendship;
  final void Function(GeoPoint p)? onLocate;

  @override
  ConsumerState<FriendSheet> createState() => _FriendSheetState();
}

class _FriendSheetState extends ConsumerState<FriendSheet> {
  String? _address;
  String? _addrFor;

  Future<void> _loadAddress(FriendLocation l) async {
    final key = '${l.lat.toStringAsFixed(4)},${l.lng.toStringAsFixed(4)}';
    if (_addrFor == key) return;
    _addrFor = key;
    try {
      // OpenStreetMap Nominatim orqali teskari geokodlash (API kalit talab qilmaydi)
      final r = await Dio().get('https://nominatim.openstreetmap.org/reverse',
          queryParameters: {'lat': l.lat, 'lon': l.lng, 'format': 'jsonv2', 'zoom': 18, 'accept-language': L10n.lang},
          options: Options(headers: {'User-Agent': 'RadarApp/1.0 (uz.livemap.radar)'}));
      final a = Map<String, dynamic>.from(r.data['address'] ?? {});
      final parts = [
        [a['road'], a['house_number']].where((x) => x != null).join(' '),
        a['suburb'] ?? a['neighbourhood'],
        a['city'] ?? a['town'] ?? a['village'],
      ].where((x) => x != null && x.toString().isNotEmpty).join(', ');
      if (mounted && parts.isNotEmpty) setState(() => _address = parts);
    } catch (_) {}
  }

  Future<void> _directions(FriendLocation l) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${l.lat},${l.lng}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.friendship;
    final l = ref.watch(liveProvider)[f.friend.id];
    if (l != null) _loadAddress(l);
    final speedKmh = l?.speed == null ? null : (l!.speed! * 3.6);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            UserAvatar(user: f.friend, radius: 28, online: l?.isLive ?? false),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.friend.displayName, style: Theme.of(context).textTheme.titleLarge),
                Text(l == null ? tr('no_location') : agoText(l.ts, live: l.isLive)),
              ]),
            ),
            if (l != null) BatteryChip(level: l.battery, charging: l.charging),
          ]),
          const SizedBox(height: 16),
          if (l != null) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(_address ?? '${l.lat.toStringAsFixed(5)}, ${l.lng.toStringAsFixed(5)}'),
              subtitle: l.blurred ? Text(tr('approximate_location')) : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.speed),
              title: Text(speedKmh == null ? '—' : '${speedKmh.toStringAsFixed(0)} km/h · ${tr('activity_${l.activity}')}'),
              subtitle: Text('${tr('updated_at')}: ${hhmm(l.ts)}'),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.center_focus_strong),
                  label: Text(tr('show_on_map')),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onLocate?.call(GeoPoint(l.lat, l.lng));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.directions),
                  label: Text(tr('directions')),
                  onPressed: () => _directions(l),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.timeline),
              label: Text(tr('route_history')),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => HistoryScreen(user: f.friend)),
              ),
            ),
            if (ref.watch(screenConsentProvider).valueOrNull?.canView.contains(f.friend.id) ?? false) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.screen_share),
                label: Text(tr('view_screen')),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ScreenViewScreen(user: f.friend)),
                ),
              ),
            ],
          ] else
            Text(f.theyShare ? tr('no_location_yet') : tr('friend_not_sharing')),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('share_my_location_with', {'name': f.friend.displayName})),
            value: f.iShare,
            onChanged: (v) async {
              try {
                await ref.read(friendsProvider.notifier).setSharing(f.id, v);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
        ]),
      ),
    );
  }
}
