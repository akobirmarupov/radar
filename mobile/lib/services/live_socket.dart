import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/storage.dart';

/// Jonli xarita uchun WebSocket: avtomatik qayta ulanish (exponential backoff 1→30 s), ping 30 s.
class LiveSocket {
  LiveSocket(this.onMessage);

  final void Function(Map<String, dynamic> msg) onMessage;
  WebSocketChannel? _ch;
  StreamSubscription? _sub;
  Timer? _ping;
  Timer? _retry;
  int _attempt = 0;
  bool _closed = false;
  bool connected = false;

  Future<void> connect() async {
    _closed = false;
    _retry?.cancel();
    final token = await TokenStorage.access();
    if (token == null) return;
    final url = AppConfig.wsUrl(await AppConfig.apiUrl(), token);
    try {
      final ch = WebSocketChannel.connect(Uri.parse(url));
      await ch.ready;
      _ch = ch;
      connected = true;
      _attempt = 0;
      _sub = ch.stream.listen(
        (data) {
          try {
            final msg = jsonDecode(data as String);
            if (msg is Map<String, dynamic>) onMessage(msg);
          } catch (_) {}
        },
        onDone: () => _onClosed(ch.closeCode),
        onError: (_) => _onClosed(null),
        cancelOnError: true,
      );
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 30), (_) => send({'type': 'ping'}));
    } catch (_) {
      _onClosed(null);
    }
  }

  void send(Map<String, dynamic> msg) {
    try {
      _ch?.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  Future<void> _onClosed(int? code) async {
    connected = false;
    _ping?.cancel();
    await _sub?.cancel();
    _sub = null;
    _ch = null;
    if (_closed) return;
    if (code == 4401) {
      // token eskirgan: istalgan so'rov interceptor orqali refresh qiladi
      try {
        await Api.call((dio) => dio.get('/me/'));
      } catch (_) {}
    }
    final delay = min(30, pow(2, _attempt).toInt());
    _attempt++;
    _retry = Timer(Duration(seconds: delay), connect);
  }

  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    _ping?.cancel();
    await _sub?.cancel();
    await _ch?.sink.close();
    _ch = null;
    connected = false;
  }
}
