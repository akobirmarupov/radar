import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/ui.dart';
import 'child_status_screen.dart';
import 'guardian_api.dart';

/// Bola telefoni: kodni kiritadi → kim ulayotganini ko'radi → ochiq rozilik beradi.
class ChildLinkScreen extends StatefulWidget {
  const ChildLinkScreen({super.key});

  @override
  State<ChildLinkScreen> createState() => _ChildLinkScreenState();
}

class _ChildLinkScreenState extends State<ChildLinkScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length < 4) return;
    setState(() => _busy = true);
    try {
      final info = await GuardianApi.previewCode(code);
      if (!mounted) return;
      final agreed = await _consent(info['guardian_name'] ?? '');
      if (agreed != true || !mounted) return;
      await GuardianApi.pair(code, true);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ChildStatusScreen()));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _consent(String guardianName) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(tr('supervision_consent_title')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: Colors.teal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  tr('supervised_by', {'name': guardianName}),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              Text(tr('supervision_consent_body', {'name': guardianName})),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('i_agree_supervision'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('this_is_child_phone'))),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            const Icon(Icons.shield_outlined, size: 72, color: Colors.teal),
            const SizedBox(height: 24),
            Text(tr('enter_pairing_code'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              style: const TextStyle(fontSize: 32, letterSpacing: 10, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(counterText: '', hintText: 'XXXXXX'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy || _code.text.trim().length < 4 ? null : _next,
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tr('continue_')),
            ),
            const SizedBox(height: 24),
            Text(tr('guardian_transparency'), style: const TextStyle(fontSize: 13, color: Colors.grey), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
