import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';

/// Ko'ruvchi: do'stining ekranini jonli ko'rish (har ~0.9 s da yangi kadr).
class ScreenViewScreen extends StatefulWidget {
  const ScreenViewScreen({super.key, required this.user});
  final PublicUser user;

  @override
  State<ScreenViewScreen> createState() => _ScreenViewScreenState();
}

class _ScreenViewScreenState extends State<ScreenViewScreen> {
  Timer? _timer;
  Uint8List? _frame;
  DateTime? _frameAt;
  String? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await Api.call((d) => d.get<List<int>>(
            '/screen/${widget.user.id}/frame/',
            options: Options(responseType: ResponseType.bytes, validateStatus: (s) => s != null && s < 500),
          ));
      if (!mounted) return;
      if (r.statusCode == 200 && r.data != null) {
        setState(() {
          _frame = Uint8List.fromList(r.data!);
          _frameAt = DateTime.now();
          _status = null;
        });
      } else if (r.statusCode == 404) {
        setState(() => _status = _frame == null ? tr('screen_waiting') : null);
      } else if (r.statusCode == 403) {
        setState(() => _status = tr('screen_not_allowed'));
      }
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stale = _frameAt != null && DateTime.now().difference(_frameAt!).inSeconds > 5;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('${widget.user.displayName} · ${tr('screen')}'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: _frame != null
            ? Stack(alignment: Alignment.topCenter, children: [
                InteractiveViewer(
                  maxScale: 4,
                  child: Image.memory(_frame!, gaplessPlayback: true, fit: BoxFit.contain,
                      width: double.infinity, height: double.infinity),
                ),
                if (stale)
                  Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(16)),
                    child: Text(tr('screen_paused'), style: const TextStyle(color: Colors.white)),
                  ),
              ])
            : Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(_status ?? tr('screen_waiting'),
                      style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                ]),
              ),
      ),
    );
  }
}
