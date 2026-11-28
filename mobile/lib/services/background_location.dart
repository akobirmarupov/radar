import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:battery_plus/battery_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/storage.dart';
import 'location_buffer.dart';

/// Fonda joylashuv yig'ish (TZ 3.3). Android: Foreground Service (type=location) + doimiy bildirishnoma.
class BackgroundLocation {
  static final _service = FlutterBackgroundService();

  static Future<void> configure() async {
    await _service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onServiceStart,
        autoStart: false,
        autoStartOnBoot: true,
        isForegroundMode: true,
        initialNotificationTitle: 'Radar',
        initialNotificationContent: 'Joylashuv ulashilmoqda',
        foregroundServiceNotificationId: 7301,
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onServiceStart,
        onBackground: onIosBackground,
      ),
    );
  }

  static Future<bool> isRunning() => _service.isRunning();

  static Future<void> start() async {
    await Prefs.setBool(Prefs.kSharingService, true);
    if (!await _service.isRunning()) {
      await _service.startService();
    }
  }

  static Future<void> stop() async {
    await Prefs.setBool(Prefs.kSharingService, false);
    if (await _service.isRunning()) {
      _service.invoke('stop');
    }
  }

  static void flushNow() => _service.invoke('flush');

  static Stream<Map<String, dynamic>?> status() => _service.on('status');
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void onServiceStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(Prefs.kSharingService) == false) {
    service.stopSelf();
    return;
  }
  final tracker = _Tracker(service);
  service.on('stop').listen((_) async {
    await tracker.stop();
    await service.stopSelf();
  });
  service.on('flush').listen((_) => tracker.flush());
  await tracker.start();
}

enum _Mode { fast, normal, still, saver }

const _intervals = {
  _Mode.fast: Duration(seconds: 5),
  _Mode.normal: Duration(seconds: 15),
  _Mode.still: Duration(seconds: 60),
  _Mode.saver: Duration(seconds: 120),
};

class _Tracker {
  _Tracker(this.service);

  final ServiceInstance service;
  final _buffer = LocationBuffer();
  final _battery = Battery();
  StreamSubscription<Position>? _sub;
  Timer? _flushTimer;
  _Mode _mode = _Mode.normal;
  Position? _lastSent;
  DateTime? _lastSentAt;
  bool _flushing = false;
  int _batteryLevel = 100;
  bool _charging = false;
  DateTime? _lastOk;

  Future<void> start() async {
    await _readBattery();
    _subscribe();
    _flushTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      await _readBattery();
      await flush();
    });
    await flush();
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _flushTimer?.cancel();
  }

  Future<void> _readBattery() async {
    try {
      _batteryLevel = await _battery.batteryLevel;
      final st = await _battery.batteryState;
      _charging = st == BatteryState.charging || st == BatteryState.full;
    } catch (_) {}
  }

  LocationSettings _settings() {
    final interval = _intervals[_mode]!;
    final accuracy = _mode == _Mode.saver ? LocationAccuracy.medium : LocationAccuracy.high;
    if (Platform.isAndroid) {
      return AndroidSettings(accuracy: accuracy, distanceFilter: 0, intervalDuration: interval);
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: accuracy,
        distanceFilter: _mode == _Mode.still ? 25 : 5,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return LocationSettings(accuracy: accuracy);
  }

  void _subscribe() {
    _sub?.cancel();
    _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      _onPosition,
      onError: (_) {},
    );
  }

  _Mode _nextMode(Position p) {
    if (_batteryLevel < 15 && !_charging) return _Mode.saver;
    final speed = p.speed < 0 ? 0 : p.speed;
    if (speed > 1.5) return _Mode.fast;
    if (speed > 0.5) return _Mode.normal;
    return _Mode.still;
  }

  String _activity(Position p) {
    final s = p.speed < 0 ? 0 : p.speed;
    if (s > 6) return 'driving';
    if (s > 2.5) return 'running';
    if (s > 0.7) return 'walking';
    return 'still';
  }

  Future<bool> _paused() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final until = prefs.getString('paused_until');
    if (until == null || until.isEmpty) return false;
    if (until == 'forever') return true;
    final t = DateTime.tryParse(until);
    return t != null && t.isAfter(DateTime.now());
  }

  Future<void> _onPosition(Position p) async {
    final mode = _nextMode(p);
    if (mode != _mode) {
      _mode = mode;
      _subscribe();
    }
    final now = DateTime.now();
    if (_lastSentAt != null) {
      final elapsed = now.difference(_lastSentAt!);
      final moved = _lastSent == null
          ? 0.0
          : Geolocator.distanceBetween(_lastSent!.latitude, _lastSent!.longitude, p.latitude, p.longitude);
      final interval = _intervals[_mode]!;
      final due = elapsed >= interval - const Duration(milliseconds: 500);
      final stillButMoved = _mode == _Mode.still && moved >= 50;
      if (!due && !stillButMoved) return;
    }
    if (await _paused()) return;

    _lastSent = p;
    _lastSentAt = now;
    await _buffer.add({
      'lat': p.latitude,
      'lng': p.longitude,
      'accuracy': p.accuracy,
      'speed': p.speed < 0 ? 0 : p.speed,
      'heading': (p.heading >= 0 && p.heading <= 360) ? p.heading : null,
      'battery': _batteryLevel,
      'charging': _charging,
      'activity': _activity(p),
      'mock': p.isMocked,
      'ts': p.timestamp.toUtc().toIso8601String(),
    });
    await flush();
  }

  Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      if (await TokenStorage.access() == null) return;
      while (true) {
        final batch = await _buffer.take(100);
        if (batch.isEmpty) break;
        try {
          await Api.call((dio) => dio.post('/location/batch/', data: {
                'points': batch.map((e) => e.$2).toList(),
              }));
          await _buffer.remove(batch.map((e) => e.$1).toList());
          _lastOk = DateTime.now();
        } on ApiException catch (e) {
          if (e.status == 400) {
            // yaroqsiz nuqtalar navbatni to'sib qo'ymasligi uchun o'chiriladi
            await _buffer.remove(batch.map((e) => e.$1).toList());
            continue;
          }
          break; // tarmoq xatosi — keyinroq
        } on DioException {
          break;
        }
        if (batch.length < 100) break;
      }
    } finally {
      _flushing = false;
      await _updateNotification();
    }
  }

  Future<void> _updateNotification() async {
    final pending = await _buffer.count();
    final t = _lastOk;
    final time = t == null ? '—' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final text = pending > 0 ? 'Oxirgi yuborish: $time · navbatda $pending' : 'Oxirgi yuborish: $time';
    if (service is AndroidServiceInstance) {
      (service as AndroidServiceInstance).setForegroundNotificationInfo(
        title: 'Joylashuv ulashilmoqda',
        content: text,
      );
    }
    service.invoke('status', {
      'last_ok': t?.toIso8601String(),
      'pending': pending,
      'mode': _mode.name,
    });
  }
}
