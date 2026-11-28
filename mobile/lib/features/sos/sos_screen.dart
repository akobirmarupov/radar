
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/ui.dart';

/// SOS: joylashuv va signal barcha do'stlarga darhol yuboriladi. Tasodifiy bosishdan himoya —
/// 3 soniya bosib turish kerak.
class SosScreen extends ConsumerStatefulWidget {
  const SosScreen({super.key});

  @override
  ConsumerState<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends ConsumerState<SosScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..addStatusListener(_onHold);
  final _msg = TextEditingController();
  int? _activeId;
  bool _sending = false;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _onHold(AnimationStatus s) {
    if (s == AnimationStatus.completed) _send();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      Map<String, dynamic> body = {'message': _msg.text.trim()};
      try {
        final p = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)));
        body = {...body, 'lat': p.latitude, 'lng': p.longitude};
      } catch (_) {}
      final r = await Api.call((d) => d.post('/sos/', data: body));
      if (mounted) setState(() => _activeId = r.data['id'] as int);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      _hold.reset();
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resolve() async {
    if (_activeId == null) return;
    try {
      await Api.call((d) => d.post('/sos/$_activeId/resolve/'));
      if (mounted) setState(() => _activeId = null);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _safe() async {
    try {
      await Api.call((d) => d.post('/safe/'));
      if (mounted) showInfo(context, tr('safe_sent'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('sos'))),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        if (_activeId != null) ...[
          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.red),
              title: Text(tr('sos_sent'), style: const TextStyle(color: Colors.black87)),
              subtitle: Text(tr('sos_sent_body'), style: const TextStyle(color: Colors.black54)),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _resolve, child: Text(tr('i_am_ok'))),
        ] else ...[
          Text(tr('sos_hint'), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TextField(controller: _msg, decoration: InputDecoration(labelText: tr('sos_message_optional'))),
          const SizedBox(height: 32),
          Center(
            child: GestureDetector(
              onTapDown: (_) => _hold.forward(),
              onTapUp: (_) => _hold.isCompleted ? null : _hold.reverse(),
              onTapCancel: () => _hold.isCompleted ? null : _hold.reverse(),
              child: AnimatedBuilder(
                animation: _hold,
                builder: (_, __) => Stack(alignment: Alignment.center, children: [
                  SizedBox(
                    width: 200,
                    height: 200,
                    child: CircularProgressIndicator(value: _hold.value, strokeWidth: 10, color: Colors.red),
                  ),
                  Container(
                    width: 170,
                    height: 170,
                    decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: _sending
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text('SOS',
                            style: TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.bold)),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(tr('hold_3s'), textAlign: TextAlign.center),
        ],
        const Divider(height: 48),
        OutlinedButton.icon(
          icon: const Icon(Icons.verified_outlined),
          label: Text(tr('safe_arrived')),
          onPressed: _safe,
        ),
      ]),
    );
  }
}

