import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/ui.dart';
import 'child_link_screen.dart';
import 'child_status_screen.dart';
import 'guardian_api.dart';
import 'parent_screen.dart';

/// Oila xavfsizligi kirish ekrani: rol tanlash yoki mavjud holatga yo'naltirish.
class GuardianEntryScreen extends StatefulWidget {
  const GuardianEntryScreen({super.key});

  @override
  State<GuardianEntryScreen> createState() => _GuardianEntryScreenState();
}

class _GuardianEntryScreenState extends State<GuardianEntryScreen> {
  bool _loading = true;
  List<GuardianLink> _links = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _links = await GuardianApi.links();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _isGuardian => _links.any((l) => l.role == 'guardian');
  bool get _isChild => _links.any((l) => l.role == 'child');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('family_safety'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_isChild)
                    _bigCard(
                      icon: Icons.shield_moon,
                      color: Colors.teal,
                      title: tr('supervised_title'),
                      subtitle: tr('supervision_active_banner'),
                      onTap: () => _go(const ChildStatusScreen()),
                    ),
                  if (_isGuardian)
                    _bigCard(
                      icon: Icons.family_restroom,
                      color: Colors.indigo,
                      title: tr('my_children'),
                      subtitle: tr('safety_alerts'),
                      onTap: () => _go(const ParentScreen()),
                    ),
                  if (_isChild || _isGuardian) const Divider(height: 32),
                  Text(tr('guardian_role_q'), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  _bigCard(
                    icon: Icons.supervisor_account,
                    color: Colors.indigo,
                    title: tr('i_am_parent'),
                    subtitle: tr('i_am_parent_desc'),
                    onTap: () => _go(const ParentScreen()),
                  ),
                  _bigCard(
                    icon: Icons.phone_android,
                    color: Colors.teal,
                    title: tr('this_is_child_phone'),
                    subtitle: tr('this_is_child_phone_desc'),
                    onTap: () => _go(const ChildLinkScreen()),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(tr('guardian_transparency'), style: const TextStyle(fontSize: 13))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Widget _bigCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
