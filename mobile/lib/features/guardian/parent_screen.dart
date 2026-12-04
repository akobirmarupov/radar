import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/ui.dart';
import '../monitor/child_messages_screen.dart';
import 'guardian_api.dart';

class ParentScreen extends StatefulWidget {
  const ParentScreen({super.key});

  @override
  State<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends State<ParentScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  List<GuardianLink> _children = const [];
  List<SafetyAlert> _alerts = const [];

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _children = await GuardianApi.links(role: 'guardian');
      _alerts = await GuardianApi.alerts();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addChild() async {
    final nameCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('add_child')),
        content: TextField(
          controller: nameCtl,
          decoration: InputDecoration(labelText: tr('child_name_optional')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('add_child'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await GuardianApi.createPairingCode(nameCtl.text.trim());
      if (!mounted) return;
      await _showCode(res['code'] as String);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _showCode(String code) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('pairing_code')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              code,
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, letterSpacing: 8),
            ),
            const SizedBox(height: 12),
            Text(tr('pairing_code_help'), textAlign: TextAlign.center),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ok')))],
      ),
    );
  }

  Future<void> _handle(SafetyAlert a) async {
    try {
      await GuardianApi.markHandled(a.id);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unhandled = _alerts.where((a) => !a.handled).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('family_safety')),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: tr('my_children')),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('safety_alerts')),
                  if (unhandled > 0) ...[
                    const SizedBox(width: 6),
                    CircleAvatar(radius: 10, backgroundColor: Colors.red, child: Text('$unhandled', style: const TextStyle(fontSize: 11, color: Colors.white))),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _tabs.index == 0
          ? FloatingActionButton.extended(onPressed: _addChild, icon: const Icon(Icons.add), label: Text(tr('add_child')))
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(controller: _tabs, children: [_childrenTab(), _alertsTab()]),
    );
  }

  Widget _childrenTab() {
    if (_children.isEmpty) {
      return _empty(Icons.family_restroom, tr('children_none'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: [
          for (final c in _children)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.phone_android)),
              title: Text(c.childDisplay),
              subtitle: const Text('Xabarlarni ko\'rish uchun bosing'),
              trailing: c.unhandledAlerts > 0
                  ? CircleAvatar(radius: 12, backgroundColor: Colors.red, child: Text('${c.unhandledAlerts}', style: const TextStyle(fontSize: 12, color: Colors.white)))
                  : const Icon(Icons.chevron_right, color: Colors.grey),
              onTap: c.childId.isEmpty
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChildMessagesScreen(childId: c.childId, title: c.childDisplay),
                      )),
            ),
        ],
      ),
    );
  }

  Widget _alertsTab() {
    if (_alerts.isEmpty) {
      return _empty(Icons.verified_user, tr('alerts_empty'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _alerts.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final a = _alerts[i];
          final color = a.risk == 'high'
              ? Colors.red
              : a.risk == 'medium'
                  ? Colors.orange
                  : Colors.blueGrey;
          return ListTile(
            leading: Icon(Icons.warning_amber_rounded, color: color),
            title: Text('${a.childLabel}: ${a.categoryLabel}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text([a.title, if (a.site.isNotEmpty) a.site, _ago(a.occurredAt)].join(' · ')),
            trailing: a.handled
                ? const Icon(Icons.done_all, color: Colors.green)
                : TextButton(onPressed: () => _handle(a), child: Text(tr('mark_handled'))),
          );
        },
      ),
    );
  }

  Widget _empty(IconData icon, String text) {
    return ListView(
      children: [
        const SizedBox(height: 80),
        Icon(icon, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: Text(text, textAlign: TextAlign.center)),
      ],
    );
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return tr('min_ago', {'n': '${d.inMinutes}'});
    if (d.inHours < 24) return tr('hour_ago', {'n': '${d.inHours}'});
    return '${t.day}.${t.month}.${t.year}';
  }
}
