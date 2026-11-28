import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Tokenlar Keystore/Keychain'da (flutter_secure_storage) saqlanadi (TZ 9).
class TokenStorage {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kAccess = 'access';
  static const _kRefresh = 'refresh';

  static Future<String?> access() => _storage.read(key: _kAccess);
  static Future<String?> refresh() => _storage.read(key: _kRefresh);

  static Future<void> save(String access, String refresh) async {
    await _storage.write(key: _kAccess, value: access);
    await _storage.write(key: _kRefresh, value: refresh);
  }

  static Future<void> clear() async {
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }
}

class Prefs {
  static const kOnboardingDone = 'onboarding_done';
  static const kPermissionsDone = 'permissions_done';
  static const kLanguage = 'language';
  static const kMapProvider = 'map_provider';
  static const kThemeMode = 'theme_mode';
  static const kDeviceId = 'device_id';
  static const kSharingService = 'sharing_service_on';

  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static Future<bool> getBool(String k, [bool def = false]) async =>
      (await _p).getBool(k) ?? def;
  static Future<void> setBool(String k, bool v) async => (await _p).setBool(k, v);
  static Future<String?> getString(String k) async => (await _p).getString(k);
  static Future<void> setString(String k, String v) async => (await _p).setString(k, v);

  static Future<String> deviceId() async {
    final p = await _p;
    var id = p.getString(kDeviceId);
    if (id == null) {
      id = const Uuid().v4();
      await p.setString(kDeviceId, id);
    }
    return id;
  }
}
