import 'package:shared_preferences/shared_preferences.dart';

/// Build vaqtida beriladigan sozlamalar: `--dart-define=API_URL=https://api.domen.uz`.
class AppConfig {
  static const String buildApiUrl =
      String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');
  static const bool hasGoogleMapsKey = bool.fromEnvironment('HAS_MAPS_KEY');
  /// SMS'siz oddiy kirish (serverda QUICK_AUTH yoqilgan bo'lishi kerak).
  static const bool simpleAuth = bool.fromEnvironment('SIMPLE_AUTH', defaultValue: true);
  static const String appVersion = '1.0.0';

  static const _kApiUrl = 'api_url_override';

  /// Sinov uchun sozlamalardan server manzilini almashtirish mumkin.
  static Future<String> apiUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final v = prefs.getString(_kApiUrl);
    return (v == null || v.isEmpty) ? buildApiUrl : v;
  }

  static Future<void> setApiUrl(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url == null || url.trim().isEmpty) {
      await prefs.remove(_kApiUrl);
    } else {
      await prefs.setString(_kApiUrl, url.trim().replaceAll(RegExp(r'/+$'), ''));
    }
  }

  static String wsUrl(String apiUrl, String token) {
    final base = apiUrl.replaceFirst(RegExp(r'^http'), 'ws');
    return '$base/ws/location/?token=${Uri.encodeQueryComponent(token)}';
  }
}
