import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';

/// Sinov uchun: backend manzilini ilovadan o'zgartirish.
Future<void> showServerDialog(BuildContext context) async {
  final ctrl = TextEditingController(text: await AppConfig.apiUrl());
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('server_address')),
      content: TextField(
        controller: ctrl,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(hintText: 'https://api.domen.uz'),
      ),
      actions: [
        TextButton(
          onPressed: () {
            ctrl.text = AppConfig.buildApiUrl;
          },
          child: Text(tr('reset')),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
      ],
    ),
  );
  if (ok == true) {
    await AppConfig.setApiUrl(ctrl.text == AppConfig.buildApiUrl ? null : ctrl.text);
  }
}
