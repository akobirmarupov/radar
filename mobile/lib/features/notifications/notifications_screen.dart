import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';

const _icons = {
  'friend_invite': Icons.person_add,
  'friend_accepted': Icons.how_to_reg,
  'geofence': Icons.place,
  'low_battery': Icons.battery_alert,
  'offline': Icons.cloud_off,
  'sos': Icons.sos,
  'safe': Icons.verified,
  'system': Icons.info_outline,
};

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<AppNotification>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.call((d) => d.get('/notifications/'));
      final items = (r.data['results'] as List).map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e))).toList();
      if (mounted) setState(() => _items = items);
      await Api.call((d) => d.post('/notifications/read-all/'));
      ref.read(unreadCountProvider.notifier).state = 0;
    } catch (e) {
      if (mounted) {
        setState(() => _items = []);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(tr('notifications'))),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? Center(child: Text(tr('no_notifications')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final n = items[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: n.type == 'sos' ? Colors.red : null,
                          foregroundColor: n.type == 'sos' ? Colors.white : null,
                          child: Icon(_icons[n.type] ?? Icons.notifications),
                        ),
                        title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.normal : FontWeight.bold)),
                        subtitle: Text(n.body),
                        trailing: Text(agoText(n.createdAt), style: Theme.of(context).textTheme.labelSmall),
                      );
                    },
                  ),
                ),
    );
  }
}
