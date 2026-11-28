import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/state.dart';
import '../../core/ui.dart';

/// Do'st qo'shish: telefon raqami, taklif kodi yoki havola (deep link).
class AddFriendScreen extends ConsumerStatefulWidget {
  const AddFriendScreen({super.key, this.initialCode});
  final String? initialCode;

  @override
  ConsumerState<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends ConsumerState<AddFriendScreen> {
  final _phone = TextEditingController();
  late final TextEditingController _code = TextEditingController(text: widget.initialCode ?? '');
  String? _myCode;
  String? _myLink;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadMyCode();
  }

  Future<void> _loadMyCode() async {
    try {
      final r = await Api.call((d) => d.get('/friends/invite-code/'));
      if (mounted) {
        setState(() {
          _myCode = r.data['code'];
          _myLink = r.data['link'];
        });
      }
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _byPhone() => _run(() async {
        final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
        if (digits.length != 9) {
          showInfo(context, tr('enter_valid_phone'));
          return;
        }
        final r = await ref.read(friendsProvider.notifier).inviteByPhone('+998$digits');
        if (!mounted) return;
        final status = r['status'];
        if (status == 'invited') {
          // foydalanuvchi hali ro'yxatdan o'tmagan — havolani ulashamiz
          await Share.share(tr('invite_share_text', {'code': r['invite_code'], 'link': r['link']}));
        } else {
          showInfo(context, tr('invite_status_$status'));
          Navigator.pop(context);
        }
      });

  Future<void> _byCode() => _run(() async {
        if (_code.text.trim().isEmpty) return;
        await ref.read(friendsProvider.notifier).inviteByCode(_code.text.trim());
        if (!mounted) return;
        showInfo(context, tr('invite_status_accepted'));
        Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('add_friend'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(tr('by_phone'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
          decoration: InputDecoration(prefixText: '+998 ', labelText: tr('phone')),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _byPhone, child: Text(tr('send_invite'))),
        const Divider(height: 48),
        Text(tr('by_code'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: tr('invite_code')),
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _busy ? null : _byCode, child: Text(tr('join'))),
        const Divider(height: 48),
        Text(tr('my_code'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            title: SelectableText(_myCode ?? '...',
                style: const TextStyle(fontSize: 24, letterSpacing: 4, fontWeight: FontWeight.bold)),
            subtitle: Text(tr('my_code_hint')),
            trailing: IconButton(
              icon: const Icon(Icons.share),
              onPressed: _myCode == null
                  ? null
                  : () => Share.share(tr('invite_share_text', {'code': _myCode!, 'link': _myLink ?? ''})),
            ),
          ),
        ),
      ]),
    );
  }
}
