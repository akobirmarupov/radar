import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../settings/server_dialog.dart';
import 'otp_screen.dart';

/// Kirish ekrani.
/// - Oddiy rejim (AppConfig.simpleAuth): ism + telefon → darhol kirish (SMS yo'q).
/// - OTP rejim: telefon → SMS kod ekraniga o'tadi.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _phone = TextEditingController();
  final _name = TextEditingController();
  bool _loading = false;

  bool get _simple => AppConfig.simpleAuth;

  Future<void> _submit() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 9) {
      showInfo(context, tr('enter_valid_phone'));
      return;
    }
    if (_simple && _name.text.trim().length < 2) {
      showInfo(context, tr('enter_name'));
      return;
    }
    setState(() => _loading = true);
    try {
      if (_simple) {
        await ref.read(authProvider.notifier).quickSignIn('+998$digits', _name.text.trim());
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        final phone = await ref.read(authProvider.notifier).requestOtp('+998$digits');
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => OtpScreen(phone: phone)));
      }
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
          Text(_simple ? tr('login_simple_subtitle') : tr('login_subtitle'), textAlign: TextAlign.center),
          const SizedBox(height: 32),
          if (_simple) ...[
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('your_name'), prefixIcon: const Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofocus: !_simple,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
            decoration: InputDecoration(prefixText: '+998 ', labelText: tr('phone'), hintText: '90 123 45 67'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(tr('phone_as_id_hint'), style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_simple ? tr('enter') : tr('get_code')),
          ),
        ]),
      ),
    );
  }
}
