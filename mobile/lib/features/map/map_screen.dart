
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../notifications/notifications_screen.dart';
import '../sos/sos_screen.dart';
import 'friend_sheet.dart';
import 'map_provider.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final Ticker _ticker;

  /// Marker silliq harakati: eski -> yangi pozitsiya interpolatsiyasi.
  final Map<String, GeoPoint> _from = {};
  final Map<String, GeoPoint> _to = {};
  Duration _animStart = Duration.zero;
  Duration _now = Duration.zero;
  static const _animDuration = Duration(milliseconds: 900);
  GeoPoint? _me;
  bool _didFit = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      _now = elapsed;
      if (_now - _animStart <= _animDuration) {
        setState(() {});
      }
    })
      ..start();
    _locateMe(move: false);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _locateMe({bool move = true}) async {
    try {
      final p = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
      if (!mounted) return;
      setState(() => _me = GeoPoint(p.latitude, p.longitude));
      if (move) _map.moveTo(_me!, 16);
    } catch (_) {}
  }

  void _onLiveChanged(Map<String, FriendLocation> live) {
    final t = _progress();
    for (final e in live.entries) {
      final target = GeoPoint(e.value.lat, e.value.lng);
      final cur = _current(e.key, t) ?? target;
      _from[e.key] = cur;
      _to[e.key] = target;
    }
    _to.removeWhere((k, _) => !live.containsKey(k));
    _from.removeWhere((k, _) => !live.containsKey(k));
    _animStart = _now;
  }

  double _progress() {
    final d = (_now - _animStart).inMilliseconds / _animDuration.inMilliseconds;
    return Curves.easeInOut.transform(d.clamp(0.0, 1.0));
  }

  GeoPoint? _current(String id, double t) {
    final a = _from[id], b = _to[id];
    if (a == null || b == null) return b;
    return GeoPoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);
  }

  void _fitAll(Map<String, FriendLocation> live) {
    final pts = [...live.values.map((l) => GeoPoint(l.lat, l.lng)), if (_me != null) _me!];
    _map.fitAll(pts);
  }

  void _openFriend(String userId) {
    final friends = ref.read(friendsProvider).valueOrNull ?? [];
    final f = friends.where((f) => f.friend.id == userId).firstOrNull;
    if (f == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FriendSheet(friendship: f, onLocate: (p) => _map.moveTo(p, 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(liveProvider, (_, next) {
      _onLiveChanged(next);
      if (!_didFit && next.isNotEmpty) {
        _didFit = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll(next));
      }
    });
    final live = ref.watch(liveProvider);
    if (_to.isEmpty && live.isNotEmpty) _onLiveChanged(live);
    final friends = ref.watch(friendsProvider).valueOrNull ?? [];
    final settings = ref.watch(appSettingsProvider);
    final me = ref.watch(authProvider).me;
    final unread = ref.watch(unreadCountProvider);
    final sos = ref.watch(sosProvider);

    final t = _progress();
    final byId = {for (final f in friends) f.friend.id: f.friend};
    final markers = <MapMarkerData>[
      for (final e in live.entries)
        if (byId[e.key] != null)
          MapMarkerData(
            id: e.key,
            point: _current(e.key, t) ?? GeoPoint(e.value.lat, e.value.lng),
            label: byId[e.key]!.displayName,
            initials: byId[e.key]!.initials,
            color: byId[e.key]!.color,
            live: e.value.isLive,
          ),
      if (_me != null && settings.mapProvider != 'google')
        MapMarkerData(id: 'me', point: _me!, label: tr('me'), initials: '', color: Colors.blue, isMe: true, live: true),
    ];

    final accepted = friends.where((f) => f.isAccepted).toList();

    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        Positioned.fill(
          child: MapProviderView(
            key: ValueKey(settings.mapProvider),
            provider: settings.mapProvider,
            controller: _map,
            markers: markers,
            initial: _me ?? const GeoPoint(41.3111, 69.2797),
            onMarkerTap: (id) => id == 'me' ? null : _openFriend(id),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              if (me != null && !me.sharingActive)
                Expanded(
                  child: Card(
                    color: Colors.orange.shade100,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.pause_circle, color: Colors.orange),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tr('sharing_paused'), style: const TextStyle(color: Colors.black87))),
                      ]),
                    ),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 8),
              _RoundButton(
                icon: Icons.notifications_outlined,
                badge: unread,
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                  if (mounted) refreshUnread(ref);
                },
              ),
            ]),
          ),
          ),
        ),
        if (sos.isNotEmpty)
          Positioned(
            top: 80,
            left: 12,
            right: 12,
            child: SafeArea(
              child: Card(
                color: Colors.red,
                child: ListTile(
                  leading: const Icon(Icons.sos, color: Colors.white),
                  title: Text(
                    tr('sos_from', {'name': byId[sos.first.userId]?.displayName ?? '?'}),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  subtitle: sos.first.message.isEmpty
                      ? null
                      : Text(sos.first.message, style: const TextStyle(color: Colors.white)),
                  onTap: () {
                    final s = sos.first;
                    if (s.lat != null) _map.moveTo(GeoPoint(s.lat!, s.lng!), 17);
                  },
                ),
              ),
            ),
          ),
        Positioned(
          right: 12,
          bottom: accepted.isEmpty ? 24 : 128,
          child: Column(children: [
            _RoundButton(icon: Icons.groups_outlined, tooltip: tr('fit_all'), onTap: () => _fitAll(live)),
            const SizedBox(height: 10),
            _RoundButton(icon: Icons.my_location, tooltip: tr('my_location'), onTap: () => _locateMe()),
            const SizedBox(height: 10),
            FloatingActionButton(
              heroTag: 'sos',
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
              child: const Text('SOS', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
        if (accepted.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _FriendStrip(friends: accepted, live: live, onTap: (id) {
              final l = live[id];
              if (l != null) _map.moveTo(GeoPoint(l.lat, l.lng), 16);
              _openFriend(id);
            }),
          ),
      ]),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, this.badge = 0, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final int badge;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      shape: const CircleBorder(),
      elevation: 3,
      color: Theme.of(context).colorScheme.surface,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: Icon(icon)),
      ),
    );
  }
}

class _FriendStrip extends StatelessWidget {
  const _FriendStrip({required this.friends, required this.live, required this.onTap});
  final List<Friendship> friends;
  final Map<String, FriendLocation> live;
  final void Function(String id) onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 112,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black26)],
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        itemCount: friends.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final f = friends[i];
          final l = live[f.friend.id];
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onTap(f.friend.id),
            child: SizedBox(
              width: 76,
              child: Column(children: [
                UserAvatar(user: f.friend, radius: 24, online: l?.isLive ?? false),
                const SizedBox(height: 4),
                Text(f.friend.displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(
                  !f.theyShare
                      ? tr('not_sharing')
                      : l == null
                          ? tr('no_location')
                          : agoText(l.ts, live: l.isLive),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

