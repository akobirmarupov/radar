import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/ui.dart';
import '../monitor/monitor_setup_screen.dart';
import 'guardian_api.dart';
import 'safe_browser_screen.dart';

/// Bola telefoni: kim nazorat qilayotganini OCHIQ ko'rsatadi + istalgan vaqtda uzish.
class ChildStatusScreen extends StatefulWidget {
  const ChildStatusScreen({super.key});

  @override
  State<ChildStatusScreen> createState() => _ChildStatusScreenState();
}

class _ChildStatusScreenState extends State<ChildStatusScreen> {
  bool _loading = true;
  List<Supervisor> _supervisors = const [];
  List<GuardianLink> _childLinks = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _supervisors = await GuardianApi.supervision();
      _childLinks = (await GuardianApi.links(role: 'child'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  String? get _linkId => _childLinks.isNotEmpty ? _childLinks.first.id : null;

  Future<void> _disconnect(String linkId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(tr('disconnect_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('disconnect'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await GuardianApi.revoke(linkId);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('supervised_title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _supervisors.isEmpty ? Colors.grey.shade200 : Colors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(_supervisors.isEmpty ? Icons.shield_outlined : Icons.verified_user,
                            color: _supervisors.isEmpty ? Colors.grey : Colors.teal, size: 36),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            _supervisors.isEmpty ? tr('not_supervised') : tr('supervision_active_banner'),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final s in _supervisors)
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.supervisor_account)),
                        title: Text(tr('supervised_by', {'name': s.name})),
                        trailing: TextButton(
                          onPressed: () => _disconnect(s.linkId),
                          child: Text(tr('disconnect'), style: const TextStyle(color: Colors.red)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (_linkId != null)
                    FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => SafeBrowserScreen(linkId: _linkId!)),
                      ),
                      icon: const Icon(Icons.travel_explore),
                      label: Text(tr('open_safe_browser')),
                    ),
                  if (_supervisors.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const MonitorSetupScreen()),
                      ),
                      icon: const Icon(Icons.forum_outlined),
                      label: const Text('Xabar nazorati'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(tr('guardian_transparency'), style: const TextStyle(fontSize: 13, color: Colors.grey)),
                ],
              ),
            ),
    );
  }
}
