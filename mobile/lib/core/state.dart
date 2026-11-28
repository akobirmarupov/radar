import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/background_location.dart';
import '../services/live_socket.dart';
import '../services/screen_share.dart';
import 'api.dart';
import 'config.dart';
import 'l10n.dart';
import 'models.dart';
import 'storage.dart';

// ---------------- Ilova sozlamalari (til, xarita, tema) ----------------

class AppSettings {
  final String lang;
  final String mapProvider;
  final ThemeMode themeMode;
  const AppSettings({required this.lang, required this.mapProvider, required this.themeMode});

  AppSettings copyWith({String? lang, String? mapProvider, ThemeMode? themeMode}) => AppSettings(
        lang: lang ?? this.lang,
        mapProvider: mapProvider ?? this.mapProvider,
        themeMode: themeMode ?? this.themeMode,
      );
}

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings(
        lang: 'uz',
        mapProvider: AppConfig.hasGoogleMapsKey ? 'google' : 'osm',
        themeMode: ThemeMode.system,
      );

  Future<void> load() async {
    final lang = await Prefs.getString(Prefs.kLanguage) ?? 'uz';
    final map = await Prefs.getString(Prefs.kMapProvider) ?? state.mapProvider;
    final theme = await Prefs.getString(Prefs.kThemeMode) ?? 'system';
    L10n.lang = lang;
    state = AppSettings(
      lang: lang,
      mapProvider: map,
      themeMode: ThemeMode.values.firstWhere((m) => m.name == theme, orElse: () => ThemeMode.system),
    );
  }

  Future<void> setLang(String lang) async {
    L10n.lang = lang;
    await Prefs.setString(Prefs.kLanguage, lang);
    state = state.copyWith(lang: lang);
    unawaited(ref.read(authProvider.notifier).updateSettings({'language': lang}).catchError((_) {}));
  }

  Future<void> setMapProvider(String p) async {
    await Prefs.setString(Prefs.kMapProvider, p);
    state = state.copyWith(mapProvider: p);
  }

  Future<void> setThemeMode(ThemeMode m) async {
    await Prefs.setString(Prefs.kThemeMode, m.name);
    state = state.copyWith(themeMode: m);
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

// ---------------- Auth ----------------

enum AuthStatus { unknown, loggedOut, loggedIn }

class AuthState {
  final AuthStatus status;
  final Me? me;
  const AuthState(this.status, [this.me]);
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Api.onSessionExpired = () {
      if (state.status == AuthStatus.loggedIn) _localLogout();
    };
    return const AuthState(AuthStatus.unknown);
  }

  Future<void> bootstrap() async {
    final token = await TokenStorage.refresh();
    if (token == null) {
      state = const AuthState(AuthStatus.loggedOut);
      return;
    }
    try {
      final r = await Api.call((d) => d.get('/me/'));
      state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data));
      await _syncPause();
    } on ApiException catch (e) {
      if (e.code == 'network') {
        // oflayn: tokenlar bor — ilovani ochamiz, keyin qayta urinamiz
        state = const AuthState(AuthStatus.loggedIn);
      } else {
        await _localLogout();
      }
    }
  }

  Future<void> reloadMe() async {
    final r = await Api.call((d) => d.get('/me/'));
    state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data));
    await _syncPause();
  }

  Future<String> requestOtp(String phone) async {
    final r = await Api.call((d) => d.post('/auth/otp/request/', data: {'phone': phone}));
    return r.data['phone'].toString();
  }

  Future<bool> verifyOtp(String phone, String code) async {
    final r = await Api.call((d) async => d.post('/auth/otp/verify/', data: {
          'phone': phone,
          'code': code,
          'device': {
            'device_id': await Prefs.deviceId(),
            'platform': Platform.isIOS ? 'ios' : 'android',
            'app_version': AppConfig.appVersion,
          },
        }));
    await TokenStorage.save(r.data['access'], r.data['refresh']);
    state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data['user']));
    await pushScreenConfig();
    return r.data['is_new'] == true;
  }

  /// SMS'siz kirish: telefon + ism → darhol token.
  Future<bool> quickSignIn(String phone, String fullName) async {
    final r = await Api.call((d) async => d.post('/auth/quick/', data: {
          'phone': phone,
          'full_name': fullName,
          'device': {
            'device_id': await Prefs.deviceId(),
            'platform': Platform.isIOS ? 'ios' : 'android',
            'app_version': AppConfig.appVersion,
          },
        }));
    await TokenStorage.save(r.data['access'], r.data['refresh']);
    state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data['user']));
    await pushScreenConfig();
    return r.data['is_new'] == true;
  }

  Future<void> updateProfile({String? fullName, String? color}) async {
    final r = await Api.call((d) => d.patch('/me/', data: {
          if (fullName != null) 'full_name': fullName,
          if (color != null) 'color': color,
        }));
    state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data));
  }

  Future<void> updateSettings(Map<String, dynamic> settings) async {
    final r = await Api.call((d) => d.patch('/me/', data: {'settings': settings}));
    state = AuthState(AuthStatus.loggedIn, Me.fromJson(r.data));
    await _syncPause();
  }

  /// Fon servisi pauzani bilishi uchun lokal nusxa.
  Future<void> _syncPause() async {
    final prefs = await SharedPreferences.getInstance();
    final me = state.me;
    final paused = me == null
        ? null
        : (me.settings['sharing_enabled'] == false ? 'forever' : me.pausedUntil);
    if (paused == null) {
      await prefs.remove('paused_until');
    } else {
      await prefs.setString('paused_until', paused);
    }
  }

  Future<void> logout() async {
    try {
      final refresh = await TokenStorage.refresh();
      if (refresh != null) {
        await Api.call((d) async =>
            d.post('/auth/logout/', data: {'refresh': refresh, 'device_id': await Prefs.deviceId()}));
      }
    } catch (_) {}
    await _localLogout();
  }

  Future<void> deleteAccount() async {
    await Api.call((d) => d.delete('/me/'));
    await _localLogout();
  }

  Future<void> _localLogout() async {
    await BackgroundLocation.stop();
    await TokenStorage.clear();
    state = const AuthState(AuthStatus.loggedOut);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

// ---------------- Do'stlar ----------------

class FriendsNotifier extends AsyncNotifier<List<Friendship>> {
  @override
  Future<List<Friendship>> build() => _fetch();

  Future<List<Friendship>> _fetch() async {
    final r = await Api.call((d) => d.get('/friends/'));
    final list = (r.data as List).map((e) => Friendship.fromJson(Map<String, dynamic>.from(e))).toList();
    ref.read(liveProvider.notifier).seed(list);
    return list;
  }

  Future<void> refresh() async {
    try {
      state = AsyncData(await _fetch());
    } catch (e, st) {
      if (!state.hasValue) state = AsyncError(e, st);
    }
  }

  Future<Map<String, dynamic>> inviteByPhone(String phone) async {
    final r = await Api.call((d) => d.post('/friends/invite/', data: {'phone': phone}));
    await refresh();
    return Map<String, dynamic>.from(r.data);
  }

  Future<void> inviteByCode(String code) async {
    await Api.call((d) => d.post('/friends/invite/', data: {'code': code}));
    await refresh();
  }

  Future<void> accept(String id, {bool share = true}) async {
    await Api.call((d) => d.post('/friends/$id/accept/', data: {'share': share}));
    await refresh();
  }

  Future<void> decline(String id) async {
    await Api.call((d) => d.post('/friends/$id/decline/'));
    await refresh();
  }

  Future<void> remove(String id) async {
    await Api.call((d) => d.delete('/friends/$id/'));
    await refresh();
  }

  Future<void> block(String id) async {
    await Api.call((d) => d.post('/friends/$id/block/'));
    await refresh();
  }

  Future<void> unblock(String id) async {
    await Api.call((d) => d.post('/friends/$id/unblock/'));
    await refresh();
  }

  Future<void> setSharing(String id, bool share) async {
    await Api.call((d) => d.patch('/friends/$id/sharing/', data: {'share': share}));
    await refresh();
  }
}

final friendsProvider = AsyncNotifierProvider<FriendsNotifier, List<Friendship>>(FriendsNotifier.new);

// ---------------- Jonli joylashuvlar ----------------

class LiveNotifier extends Notifier<Map<String, FriendLocation>> {
  @override
  Map<String, FriendLocation> build() => {};

  void seed(List<Friendship> friends) {
    final next = <String, FriendLocation>{};
    for (final f in friends) {
      final loc = f.location;
      if (f.isAccepted && loc != null) {
        final cur = state[f.friend.id];
        next[f.friend.id] = (cur != null && cur.ts.isAfter(loc.ts)) ? cur : loc;
      }
    }
    state = next;
  }

  void snapshot(List items) {
    final next = {...state};
    for (final i in items) {
      final loc = FriendLocation.fromJson(Map<String, dynamic>.from(i));
      next[loc.userId] = loc;
    }
    state = next;
  }

  void update(Map<String, dynamic> msg) {
    final loc = FriendLocation.fromJson(msg);
    state = {...state, loc.userId: loc.copyWith(online: true)};
  }

  void presence(Map<String, dynamic> msg) {
    final id = msg['user_id'].toString();
    final cur = state[id];
    if (cur == null) return;
    state = {...state, id: cur.copyWith(online: msg['online'] == true, lastSeen: parseDate(msg['last_seen']))};
  }
}

final liveProvider = NotifierProvider<LiveNotifier, Map<String, FriendLocation>>(LiveNotifier.new);

// ---------------- SOS va bildirishnomalar (WS orqali) ----------------

class SosAlert {
  final int id;
  final String userId;
  final double? lat;
  final double? lng;
  final String message;
  SosAlert(this.id, this.userId, this.lat, this.lng, this.message);
}

class SosNotifier extends Notifier<List<SosAlert>> {
  @override
  List<SosAlert> build() => [];

  void add(Map<String, dynamic> m) {
    state = [
      SosAlert(m['id'] as int, m['user_id'].toString(), (m['lat'] as num?)?.toDouble(),
          (m['lng'] as num?)?.toDouble(), (m['message'] ?? '').toString()),
      ...state.where((s) => s.id != m['id']),
    ];
  }

  void resolve(int id) => state = state.where((s) => s.id != id).toList();
}

final sosProvider = NotifierProvider<SosNotifier, List<SosAlert>>(SosNotifier.new);

final unreadCountProvider = StateProvider<int>((ref) => 0);

/// Ilova ichida ko'rsatiladigan oxirgi bildirishnoma (SnackBar uchun).
final incomingNotificationProvider = StateProvider<Map<String, dynamic>?>((ref) => null);

Future<void> refreshUnread(WidgetRef ref) async {
  try {
    final r = await Api.call((d) => d.get('/notifications/unread-count/'));
    ref.read(unreadCountProvider.notifier).state = (r.data['count'] as num).toInt();
  } catch (_) {}
}

// ---------------- WebSocket boshqaruvi ----------------

final liveSocketProvider = Provider<LiveSocket>((ref) {
  late final LiveSocket socket;
  socket = LiveSocket((msg) {
    switch (msg['type']) {
      case 'snapshot':
        ref.read(liveProvider.notifier).snapshot(msg['friends'] as List? ?? []);
      case 'location.update':
        ref.read(liveProvider.notifier).update(msg);
      case 'presence':
        ref.read(liveProvider.notifier).presence(msg);
      case 'friends.changed':
        ref.read(friendsProvider.notifier).refresh();
      case 'sos':
        ref.read(sosProvider.notifier).add(msg);
      case 'sos.resolved':
        ref.read(sosProvider.notifier).resolve(msg['id'] as int);
      case 'notification':
        ref.read(unreadCountProvider.notifier).state++;
        ref.read(incomingNotificationProvider.notifier).state = msg;
        if (msg['kind'] == 'friend_invite' || msg['kind'] == 'friend_accepted') {
          ref.read(friendsProvider.notifier).refresh();
        }
    }
  });
  ref.onDispose(socket.close);
  return socket;
});


/// Native ekran-ulashish xizmatiga joriy server manzili va tokenlarni beradi.
Future<void> pushScreenConfig() async {
  try {
    final api = await AppConfig.apiUrl();
    final access = await TokenStorage.access();
    final refresh = await TokenStorage.refresh();
    if (access != null && refresh != null) {
      await ScreenShare.setConfig(api, access, refresh);
    }
  } catch (_) {}
}

typedef ScreenConsents = ({Set<String> sharedWith, Set<String> canView});

final screenConsentProvider = FutureProvider.autoDispose<ScreenConsents>((ref) async {
  final r = await Api.call((d) => d.get('/screen/consent/'));
  Set<String> ids(String k) => ((r.data[k] as List?) ?? []).map((e) => e['id'].toString()).toSet();
  return (sharedWith: ids('shared_with'), canView: ids('can_view'));
});
