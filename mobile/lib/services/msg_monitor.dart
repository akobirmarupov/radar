import 'package:flutter/services.dart';

import '../core/state.dart';

/// Android bildirishnoma o'qish (xabar nazorati) bilan bog'lovchi.
/// Ekran ulashish bilan bir xil native kanal va SharedPreferences'dan foydalanadi,
/// shuning uchun token/server manzili `pushScreenConfig()` orqali beriladi.
class MsgMonitor {
  static const _ch = MethodChannel('uz.livemap.radar/screen');

  static Future<T> _call<T>(String m, [Map<String, dynamic>? a, T? def]) async {
    try {
      final r = await _ch.invokeMethod(m, a);
      return (r as T?) ?? def as T;
    } catch (_) {
      return def as T;
    }
  }

  static Future<bool> isSupported() => _call('isSupported', null, false);
  static Future<bool> isNotificationAccessEnabled() =>
      _call('isNotificationAccessEnabled', null, false);
  static Future<void> openNotificationAccessSettings() =>
      _call('openNotificationAccessSettings', null, null);
  static Future<bool> isMonitoring() => _call('isMonitoring', null, false);

  /// Nazoratni yoqish/o'chirish. Yoqishdan oldin token va server manzilini native'ga beradi.
  static Future<void> setMonitoring(bool on) async {
    if (on) await pushScreenConfig();
    await _call('setMonitoring', {'on': on}, null);
  }
}
