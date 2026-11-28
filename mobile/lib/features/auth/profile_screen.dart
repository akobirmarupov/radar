import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';

const markerColors = ['#E53935', '#8E24AA', '#3949AB', '#039BE5', '#00897B', '#7CB342', '#FB8C00', '#6D4C41'];

/// Profil yaratish / tahrirlash: ism va xaritadagi marker rangi.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.isSetup = false});
  final bool isSetup;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _name;
  late String _color;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authProvider).me;
    _name = TextEditingController(text: me?.fullName ?? '');
    _color = me?.color ?? markerColors[2];
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showInfo(context, tr('enter_name'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).updateProfile(fullName: _name.text.trim(), color: _color);
      if (mounted && !widget.isSetup) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = PublicUser(id: '', fullName: _name.text, phone: '', color: parseColor(_color));
    return Scaffold(
      appBar: AppBar(title: Text(widget.isSetup ? tr('create_profile') : tr('profile'))),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Center(child: UserAvatar(user: preview, radius: 48)),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: tr('your_name')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 24),
        Text(tr('marker_color'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final c in markerColors)
            GestureDetector(
              onTap: () => setState(() => _color = c),
              child: CircleAvatar(
                radius: 22,
                backgroundColor: parseColor(c),
                child: _color == c ? const Icon(Icons.check, color: Colors.white) : null,
              ),
            ),
        ]),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(tr('save')),
        ),
      ]),
    );
  }
}
