import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../../services/screen_share.dart';

/// Egasi uchun: ekranni ulashishni yoqish/o'chirish va qaysi do'st ko'ra olishini tanlash.
class ScreenShareSetupScreen extends ConsumerStatefulWidget {
  const ScreenShareSetupScreen({super.key});

  @override
  ConsumerState<ScreenShareSetupScreen> createState() => _State();
}

class _State extends ConsumerState<ScreenShareSetupScreen> with WidgetsBindingObserver {
  bool _supported = true;
  bool _accessOn = false;
  bool _sharing = false;
  bool _loading = true;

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
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final sup = await ScreenShare.isSupported();
    final acc = await ScreenShare.isAccessibilityEnabled();
    final sh = await ScreenShare.isSharing();
    if (!mounted) return;
    setState(() {
      _supported = sup;
      _accessOn = acc;
      _sharing = sh;
      _loading = false;
    });
  }

  Future<void> _toggleSharing(bool on) async {
    if (on && !_accessOn) {
      await ScreenShare.openAccessibilitySettings();
      return;
    }
    await pushScreenConfig();
    await ScreenShare.setSharing(on);
    setState(() => _sharing = on);
  }

  Future<void> _setConsent(String userId, bool enabled) async {
    try {
      await Api.call((d) => d.post('/screen/consent/', data: {'user_id': userId, 'enabled': enabled}));
      ref.invalidate(screenConsentProvider);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_supported) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('screen_share'))),
        body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(tr('screen_not_supported')))),
      );
    }
    final friends = (ref.watch(friendsProvider).valueOrNull ?? []).where((f) => f.isAccepted).toList();
    final consent = ref.watch(screenConsentProvider).valueOrNull;
    final shared = consent?.sharedWith ?? {};

    return Scaffold(
      appBar: AppBar(title: Text(tr('screen_share'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: Colors.amber.withValues(alpha: 0.15),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(tr('screen_share_note')),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Icon(_accessOn ? Icons.check_circle : Icons.accessibility_new,
                color: _accessOn ? Colors.green : null),
            title: Text(tr('enable_accessibility')),
            subtitle: Text(_accessOn ? tr('accessibility_enabled') : tr('accessibility_not_enabled')),
            trailing: _accessOn ? null : FilledButton(onPressed: ScreenShare.openAccessibilitySettings, child: Text(tr('grant'))),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.screen_share),
          title: Text(tr('share_my_screen')),
          subtitle: Text(_sharing ? tr('screen_sharing_on') : tr('screen_sharing_off')),
          value: _sharing,
          onChanged: _accessOn ? _toggleSharing : (v) => _toggleSharing(v),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(tr('who_can_see_screen'), style: Theme.of(context).textTheme.titleMedium),
        ),
        if (friends.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(tr('no_friends'))),
        for (final f in friends)
          SwitchListTile(
            secondary: UserAvatar(user: f.friend, radius: 18),
            title: Text(f.friend.displayName),
            value: shared.contains(f.friend.id),
            onChanged: (v) => _setConsent(f.friend.id, v),
          ),
      ]),
    );
  }
}
