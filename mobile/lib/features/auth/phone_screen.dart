import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../settings/server_dialog.dart';
import 'otp_screen.dart';

class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _ctrl = TextEditingController();
  bool _loading = false;

  Future<void> _submit() async {
    final digits = _ctrl.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 9) {
      showInfo(context, tr('enter_valid_phone'));
      return;
    }
    setState(() => _loading = true);
    try {
      final phone = await ref.read(authProvider.notifier).requestOtp('+998$digits');
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => OtpScreen(phone: phone)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(
          tooltip: tr('server_address'),
          icon: const Icon(Icons.dns_outlined),
          onPressed: () => showServerDialog(context),
        ),
      ]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Icon(Icons.radar, size: 72, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 24),
          Text(tr('login_title'), style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(tr('login_subtitle'), textAlign: TextAlign.center),
          const SizedBox(height: 32),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.phone,
            autofocus: true,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
            decoration: InputDecoration(prefixText: '+998 ', labelText: tr('phone'), hintText: '90 123 45 67'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(tr('get_code')),
          ),
        ]),
      ),
    );
  }
}
