import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/l10n.dart';
import '../core/state.dart';
import '../core/storage.dart';
import '../services/background_location.dart';
import 'friends/add_friend_screen.dart';
import 'friends/friends_screen.dart';
import 'map/map_screen.dart';
import 'places/places_screen.dart';
import 'settings/settings_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  StreamSubscription<Uri>? _links;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    ref.read(liveSocketProvider).connect();
    pushScreenConfig();
    refreshUnread(ref);
    ref.read(authProvider.notifier).reloadMe().catchError((_) {});
    // Ulashish servisi: foydalanuvchi o'chirmagan bo'lsa va ruxsat bo'lsa — ishga tushiramiz
    final wanted = await Prefs.getBool(Prefs.kSharingService, true);
    if (wanted && await Permission.locationWhenInUse.isGranted) {
      await BackgroundLocation.start();
    }
    final links = AppLinks();
    final initial = await links.getInitialLink();
    if (initial != null) _handleLink(initial);
    _links = links.uriLinkStream.listen(_handleLink);
  }

  void _handleLink(Uri uri) {
    // radar://invite/CODE
    final segs = uri.pathSegments;
    String? code;
    if (uri.host == 'invite' && segs.isNotEmpty) code = segs.first;
    if (segs.length >= 2 && segs[segs.length - 2] == 'invite') code = segs.last;
    if (code == null || !mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => AddFriendScreen(initialCode: code)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final socket = ref.read(liveSocketProvider);
    if (state == AppLifecycleState.resumed) {
      if (!socket.connected) socket.connect();
      ref.read(friendsProvider.notifier).refresh();
      refreshUnread(ref);
      BackgroundLocation.flushNow();
    } else if (state == AppLifecycleState.paused) {
      // UI fonda — jonli xarita kerak emas; joylashuvni fon servisi yuboradi
      socket.close();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appSettingsProvider); // til o'zgarsa qayta chizish
    ref.listen(incomingNotificationProvider, (_, n) {
      if (n == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${n['title']}: ${n['body']}'),
        backgroundColor: n['kind'] == 'sos' ? Colors.red : null,
      ));
    });
    final incoming = (ref.watch(friendsProvider).valueOrNull ?? []).where((f) => f.isIncoming).length;

    return Scaffold(
      body: IndexedStack(index: _tab, children: const [
        MapScreen(),
        FriendsScreen(),
        PlacesScreen(),
        SettingsScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map), label: tr('map')),
          NavigationDestination(
            icon: Badge(isLabelVisible: incoming > 0, label: Text('$incoming'), child: const Icon(Icons.people_outline)),
            selectedIcon: const Icon(Icons.people),
            label: tr('friends'),
          ),
          NavigationDestination(icon: const Icon(Icons.place_outlined), selectedIcon: const Icon(Icons.place), label: tr('places')),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: tr('settings')),
        ],
      ),
    );
  }
}
