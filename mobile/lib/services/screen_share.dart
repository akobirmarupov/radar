import 'package:flutter/services.dart';

/// Android native (Accessibility) bilan bog'lovchi. Faqat Android'da ishlaydi.
class ScreenShare {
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
  static Future<bool> isAccessibilityEnabled() => _call('isAccessibilityEnabled', null, false);
  static Future<void> openAccessibilitySettings() => _call('openAccessibilitySettings', null, null);
  static Future<void> setConfig(String api, String access, String refresh) =>
      _call('setConfig', {'api': api, 'access': access, 'refresh': refresh}, null);
  static Future<void> setSharing(bool on) => _call('setSharing', {'on': on}, null);
  static Future<bool> isSharing() => _call('isSharing', null, false);
}
