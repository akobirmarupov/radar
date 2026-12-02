import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../../services/background_location.dart';
import '../auth/profile_screen.dart';
import '../guardian/guardian_entry_screen.dart';
import '../screen/screen_share_setup_screen.dart';
import 'battery_guide_screen.dart';
import 'server_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _serviceOn = false;

  @override
  void initState() {
    super.initState();
    BackgroundLocation.isRunning().then((v) => mounted ? setState(() => _serviceOn = v) : null);
  }

  Future<void> _update(Map<String, dynamic> s) async {
    try {
      await ref.read(authProvider.notifier).updateSettings(s);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _pause() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(tr('pause_1h')), onTap: () => Navigator.pop(ctx, '1')),
          ListTile(title: Text(tr('pause_8h')), onTap: () => Navigator.pop(ctx, '8')),
          ListTile(title: Text(tr('pause_forever')), onTap: () => Navigator.pop(ctx, 'forever')),
        ]),
      ),
    );
    if (choice == null) return;
    final value = choice == 'forever'
        ? 'forever'
        : DateTime.now().add(Duration(hours: int.parse(choice))).toUtc().toIso8601String();
    await _update({'paused_until': value});
  }

  Future<void> _toggleService(bool on) async {
    if (on) {
      await BackgroundLocation.start();
    } else {
      await BackgroundLocation.stop();
    }
    setState(() => _serviceOn = on);
  }

  Future<void> _whoSeesMe() async {
    try {
      final r = await Api.call((d) => d.get('/me/viewers/'));
      final viewers = (r.data['viewers'] as List).map((e) => PublicUser.fromJson(Map<String, dynamic>.from(e))).toList();
      final views = r.data['history_views'] as List;
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
            Text(tr('who_sees_me'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (viewers.isEmpty) Text(tr('nobody_sees')),
            for (final u in viewers) ListTile(leading: UserAvatar(user: u), title: Text(u.displayName)),
            const Divider(height: 32),
            Text(tr('history_viewed_by'), style: Theme.of(context).textTheme.titleMedium),
            if (views.isEmpty) Text(tr('nobody')),
            for (final v in views)
              ListTile(
                dense: true,
                title: Text(v['user'] == null ? '?' : PublicUser.fromJson(Map<String, dynamic>.from(v['user'])).displayName),
                trailing: Text(agoText(parseDate(v['at']))),
              ),
          ]),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('delete_account')),
        content: Text(tr('delete_account_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authProvider.notifier).deleteAccount();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).me;
    final app = ref.watch(appSettingsProvider);
    final sn = ref.read(appSettingsProvider.notifier);
    if (me == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final paused = me.pausedUntil;
    final user = PublicUser(id: me.id, fullName: me.fullName, phone: me.phone, color: parseColor(me.color), avatar: me.avatar);

    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: ListView(children: [
        ListTile(
          leading: UserAvatar(user: user, radius: 26),
          title: Text(user.displayName),
          subtitle: Text(me.phone),
          trailing: const Icon(Icons.edit),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
        ),
        _Header(tr('privacy')),
        SwitchListTile(
          secondary: const Icon(Icons.share_location),
          title: Text(tr('location_sharing')),
          subtitle: Text(_serviceOn ? tr('service_running') : tr('service_stopped')),
          value: _serviceOn,
          onChanged: _toggleService,
        ),
        ListTile(
          leading: const Icon(Icons.pause_circle_outline),
          title: Text(tr('pause_sharing')),
          subtitle: Text(paused == null
              ? tr('not_paused')
              : paused == 'forever'
                  ? tr('paused_forever')
                  : tr('paused_until', {'t': hhmm(DateTime.parse(paused).toLocal())})),
          trailing: paused == null
              ? null
              : TextButton(onPressed: () => _update({'paused_until': null}), child: Text(tr('resume'))),
          onTap: _pause,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.blur_on),
          title: Text(tr('approximate_mode')),
          subtitle: Text(tr('approximate_mode_body')),
          value: me.blur,
          onChanged: (v) => _update({'blur': v}),
        ),
        ListTile(
          leading: const Icon(Icons.visibility_outlined),
          title: Text(tr('who_sees_me')),
          onTap: _whoSeesMe,
        ),
        ListTile(
          leading: const Icon(Icons.screen_share_outlined),
          title: Text(tr('screen_share')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScreenShareSetupScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.family_restroom),
          title: Text(tr('family_safety')),
          subtitle: Text(tr('family_safety_desc')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GuardianEntryScreen())),
        ),
        _Header(tr('notifications')),
        SwitchListTile(
          secondary: const Icon(Icons.battery_alert),
          title: Text(tr('low_battery_alerts')),
          value: me.settings['low_battery_alerts'] != false,
          onChanged: (v) => _update({'low_battery_alerts': v}),
        ),
        _Header(tr('app')),
        ListTile(
          leading: const Icon(Icons.map_outlined),
          title: Text(tr('map_provider')),
          trailing: DropdownButton<String>(
            value: app.mapProvider,
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: 'google', child: Text('Google${AppConfig.hasGoogleMapsKey ? '' : ' (API key yo\'q)'}')),
              const DropdownMenuItem(value: 'osm', child: Text('OpenStreetMap')),
            ],
            onChanged: (v) => v == null ? null : sn.setMapProvider(v),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(tr('language')),
          trailing: DropdownButton<String>(
            value: app.lang,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'uz', child: Text("O'zbek")),
              DropdownMenuItem(value: 'ru', child: Text('Русский')),
              DropdownMenuItem(value: 'en', child: Text('English')),
            ],
            onChanged: (v) => v == null ? null : sn.setLang(v),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: Text(tr('theme')),
          trailing: DropdownButton<ThemeMode>(
            value: app.themeMode,
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(value: ThemeMode.system, child: Text(tr('theme_system'))),
              DropdownMenuItem(value: ThemeMode.light, child: Text(tr('theme_light'))),
              DropdownMenuItem(value: ThemeMode.dark, child: Text(tr('theme_dark'))),
            ],
            onChanged: (v) => v == null ? null : sn.setThemeMode(v),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.battery_saver),
          title: Text(tr('autostart_guide')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BatteryGuideScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.dns_outlined),
          title: Text(tr('server_address')),
          onTap: () => showServerDialog(context),
        ),
        _Header(tr('account')),
        ListTile(
          leading: const Icon(Icons.devices),
          title: Text(tr('logout_all')),
          onTap: () async {
            try {
              await Api.call((d) => d.post('/auth/logout-all/'));
              await ref.read(authProvider.notifier).logout();
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: Text(tr('logout')),
          onTap: () => ref.read(authProvider.notifier).logout(),
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: Text(tr('delete_account'), style: const TextStyle(color: Colors.red)),
          onTap: _deleteAccount,
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Pro ${AppConfig.appVersion}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
      );
}
