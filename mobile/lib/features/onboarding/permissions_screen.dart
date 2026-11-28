import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/l10n.dart';
import '../settings/battery_guide_screen.dart';

/// Rozilik va ruxsatlar: joylashuv → «Doim» → bildirishnoma → batareya (TZ 7.2).
/// Ruxsat so'rashdan OLDIN aniq rozilik oynasi (prominent disclosure) ko'rsatiladi.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> with WidgetsBindingObserver {
  bool _consent = false;
  PermissionStatus _loc = PermissionStatus.denied;
  PermissionStatus _always = PermissionStatus.denied;
  PermissionStatus _notif = PermissionStatus.denied;
  PermissionStatus _media = PermissionStatus.denied;
  PermissionStatus _battery = PermissionStatus.denied;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final loc = await Permission.locationWhenInUse.status;
    final always = await Permission.locationAlways.status;
    final notif = await Permission.notification.status;
    final media = await Permission.videos.status;
    final battery = Platform.isAndroid ? await Permission.ignoreBatteryOptimizations.status : PermissionStatus.granted;
    if (!mounted) return;
    setState(() {
      _loc = loc;
      _always = always;
      _notif = notif;
      _media = media;
      _battery = battery;
    });
  }

  Future<void> _request(Permission p) async {
    final s = await p.request();
    if (s.isPermanentlyDenied) await openAppSettings();
    await _refresh();
  }

  Future<void> _requestMulti(List<Permission> ps) async {
    final res = await ps.request();
    if (res.values.any((s) => s.isPermanentlyDenied)) await openAppSettings();
    await _refresh();
  }

  Future<void> _showDisclosure() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.location_on),
        title: Text(tr('disclosure_title')),
        content: SingleChildScrollView(child: Text(tr('disclosure_body'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('decline'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('agree'))),
        ],
      ),
    );
    if (ok == true) setState(() => _consent = true);
  }

  Widget _step(int n, String title, String body, PermissionStatus status, VoidCallback? onTap) {
    final done = status.isGranted;
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: done ? const Icon(Icons.check) : Text('$n')),
        title: Text(title),
        subtitle: Text(body),
        trailing: done
            ? null
            : FilledButton.tonal(onPressed: onTap, child: Text(tr('allow'))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('permissions'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!_consent) ...[
          Text(tr('disclosure_short'), style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          FilledButton(onPressed: _showDisclosure, child: Text(tr('read_and_agree'))),
        ] else ...[
          _step(1, tr('perm_location'), tr('perm_location_body'), _loc, () => _request(Permission.locationWhenInUse)),
          _step(2, tr('perm_always'), tr('perm_always_body'), _always,
              _loc.isGranted ? () => _request(Permission.locationAlways) : null),
          _step(3, tr('perm_notifications'), tr('perm_notifications_body'), _notif,
              () => _request(Permission.notification)),
          _step(4, tr('perm_media'), tr('perm_media_body'), _media,
              () => _requestMulti([Permission.videos, Permission.photos])),
          if (Platform.isAndroid)
            _step(5, tr('perm_battery'), tr('perm_battery_body'), _battery,
                () => _request(Permission.ignoreBatteryOptimizations)),
          const SizedBox(height: 8),
          if (Platform.isAndroid)
            TextButton.icon(
              icon: const Icon(Icons.help_outline),
              label: Text(tr('autostart_guide')),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BatteryGuideScreen())),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loc.isGranted ? widget.onDone : null,
            child: Text(tr('continue')),
          ),
          if (!_always.isGranted)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('always_warning'), style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ]),
    );
  }
}
