import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n.dart';
import 'models.dart';

void showError(BuildContext context, Object e) {
  final msg = ApiException.from(e).toString();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

void showInfo(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// «hozir onlayn» / «5 daqiqa oldin»
String agoText(DateTime? t, {bool live = false}) {
  if (live) return tr('online_now');
  if (t == null) return tr('unknown');
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return tr('just_now');
  if (d.inMinutes < 60) return tr('min_ago', {'n': '${d.inMinutes}'});
  if (d.inHours < 24) return tr('hours_ago', {'n': '${d.inHours}'});
  return tr('days_ago', {'n': '${d.inDays}'});
}

String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.radius = 22, this.online});
  final PublicUser user;
  final double radius;
  final bool? online;

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: user.color,
      backgroundImage: user.avatar != null ? NetworkImage(user.avatar!) : null,
      child: user.avatar == null
          ? Text(user.initials, style: TextStyle(color: Colors.white, fontSize: radius * 0.7))
          : null,
    );
    if (online == null) return avatar;
    return Stack(children: [
      avatar,
      Positioned(
        right: 0,
        bottom: 0,
        child: Container(
          width: radius * 0.55,
          height: radius * 0.55,
          decoration: BoxDecoration(
            color: online! ? Colors.green : Colors.grey,
            shape: BoxShape.circle,
            border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
          ),
        ),
      ),
    ]);
  }
}

class BatteryChip extends StatelessWidget {
  const BatteryChip({super.key, required this.level, this.charging = false});
  final int? level;
  final bool charging;

  @override
  Widget build(BuildContext context) {
    if (level == null) return const SizedBox.shrink();
    final l = level!;
    final icon = charging
        ? Icons.battery_charging_full
        : l > 80
            ? Icons.battery_full
            : l > 40
                ? Icons.battery_5_bar
                : l > 15
                    ? Icons.battery_3_bar
                    : Icons.battery_alert;
    final color = l <= 15 && !charging ? Colors.red : null;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: color),
      Text('$l%', style: TextStyle(fontSize: 12, color: color)),
    ]);
  }
}
