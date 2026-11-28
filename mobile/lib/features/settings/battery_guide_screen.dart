import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/l10n.dart';

/// Ishlab chiqaruvchilar uchun «Autostart» va batareya optimizatsiyasi yo'riqnomasi (TZ 3.3).
class BatteryGuideScreen extends StatelessWidget {
  const BatteryGuideScreen({super.key});

  static const _brands = ['xiaomi', 'samsung', 'huawei', 'oppo', 'vivo'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('autostart_guide'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('battery_guide_intro')),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: () => Permission.ignoreBatteryOptimizations.request(),
          child: Text(tr('disable_battery_opt')),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: openAppSettings, child: Text(tr('open_app_settings'))),
        const SizedBox(height: 16),
        for (final b in _brands)
          Card(
            child: ExpansionTile(
              title: Text(b[0].toUpperCase() + b.substring(1)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [Align(alignment: Alignment.centerLeft, child: Text(tr('guide_$b')))],
            ),
          ),
      ]),
    );
  }
}
