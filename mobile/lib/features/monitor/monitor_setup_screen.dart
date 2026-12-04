import 'package:flutter/material.dart';

import '../../services/msg_monitor.dart';

/// Bola telefoni: ilxabar xabarlari nazoratini yoqish (shaffof — ota-ona ko'rishi aytiladi).
class MonitorSetupScreen extends StatefulWidget {
  const MonitorSetupScreen({super.key});

  @override
  State<MonitorSetupScreen> createState() => _MonitorSetupScreenState();
}

class _MonitorSetupScreenState extends State<MonitorSetupScreen> with WidgetsBindingObserver {
  bool _supported = true;
  bool _accessOn = false;
  bool _monitoring = false;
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
    final sup = await MsgMonitor.isSupported();
    final acc = await MsgMonitor.isNotificationAccessEnabled();
    final on = await MsgMonitor.isMonitoring();
    if (!mounted) return;
    setState(() {
      _supported = sup;
      _accessOn = acc;
      _monitoring = on;
      _loading = false;
    });
  }

  Future<void> _toggle(bool on) async {
    if (on && !_accessOn) {
      await MsgMonitor.openNotificationAccessSettings();
      return;
    }
    await MsgMonitor.setMonitoring(on);
    if (!mounted) return;
    setState(() => _monitoring = on);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Xabar nazorati')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !_supported
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Bu qurilmada mavjud emas (faqat Android).',
                        textAlign: TextAlign.center),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'Yoqilsa, Telegram va boshqa ilxabar ilovalaridan kelgan xabarlar '
                        '(kim va nima yozgani) ota-onangizga ko\'rinadi. Bu ochiq nazorat.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: Icon(
                        _accessOn ? Icons.check_circle : Icons.notifications_active,
                        color: _accessOn ? Colors.green : Colors.orange,
                      ),
                      title: const Text('Bildirishnoma o\'qish ruxsati'),
                      subtitle: Text(_accessOn ? 'Berilgan' : 'Berilmagan — bosib yoqing'),
                      trailing: _accessOn
                          ? null
                          : FilledButton(
                              onPressed: MsgMonitor.openNotificationAccessSettings,
                              child: const Text('Ruxsat'),
                            ),
                    ),
                    const Divider(),
                    SwitchListTile(
                      value: _monitoring,
                      onChanged: _toggle,
                      title: const Text('Nazoratni yoqish'),
                      subtitle: Text(
                        _monitoring ? 'Yoqilgan' : 'O\'chirilgan',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'Eslatma: faqat bildirishnoma chiqqan kiruvchi xabarlar tushadi. '
                        'Siz o\'zingiz yozgan yoki ovozsiz (mute) chatlar tushmaydi.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
    );
  }
}
