import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';

final circlesProvider = FutureProvider.autoDispose<List<Circle>>((ref) async {
  final r = await Api.call((d) => d.get('/circles/'));
  return (r.data as List).map((e) => Circle.fromJson(Map<String, dynamic>.from(e))).toList();
});

/// Circle'lar: «Oila», «Do'stlar», «Jamoa» — har biri uchun alohida ulashish sozlamasi.
class CirclesScreen extends ConsumerWidget {
  const CirclesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Circle? circle]) async {
    final friends = (ref.read(friendsProvider).valueOrNull ?? []).where((f) => f.isAccepted).toList();
    final name = TextEditingController(text: circle?.name ?? '');
    final selected = {...?circle?.members.map((m) => m.id)};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(circle == null ? tr('new_circle') : circle.name),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              TextField(controller: name, decoration: InputDecoration(labelText: tr('circle_name'), hintText: tr('circle_hint'))),
              const SizedBox(height: 12),
              for (final f in friends)
                CheckboxListTile(
                  value: selected.contains(f.friend.id),
                  title: Text(f.friend.displayName),
                  onChanged: (v) => setState(() => v == true ? selected.add(f.friend.id) : selected.remove(f.friend.id)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      final body = {'name': name.text.trim(), 'member_ids': selected.toList()};
      await Api.call((d) => circle == null ? d.post('/circles/', data: body) : d.patch('/circles/${circle.id}/', data: body));
      ref.invalidate(circlesProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(circlesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('circles'))),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(context, ref), child: const Icon(Icons.add)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
        data: (list) => list.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(tr('no_circles'), textAlign: TextAlign.center)))
            : ListView(children: [
                for (final c in list)
                  ExpansionTile(
                    leading: const Icon(Icons.group_work),
                    title: Text(c.name),
                    subtitle: Text(tr('members_n', {'n': '${c.members.length}'})),
                    children: [
                      Wrap(spacing: 8, children: [for (final m in c.members) Chip(avatar: UserAvatar(user: m, radius: 12), label: Text(m.displayName))]),
                      OverflowBar(alignment: MainAxisAlignment.end, children: [
                        TextButton(
                          onPressed: () => _sharing(context, ref, c, false),
                          child: Text(tr('stop_sharing_circle')),
                        ),
                        TextButton(
                          onPressed: () => _sharing(context, ref, c, true),
                          child: Text(tr('share_with_circle')),
                        ),
                        if (c.isOwner) ...[
                          IconButton(icon: const Icon(Icons.edit), onPressed: () => _edit(context, ref, c)),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              try {
                                await Api.call((d) => d.delete('/circles/${c.id}/'));
                                ref.invalidate(circlesProvider);
                              } catch (e) {
                                if (context.mounted) showError(context, e);
                              }
                            },
                          ),
                        ] else
                          TextButton(
                            onPressed: () async {
                              await Api.call((d) => d.post('/circles/${c.id}/leave/'));
                              ref.invalidate(circlesProvider);
                            },
                            child: Text(tr('leave')),
                          ),
                      ]),
                    ],
                  ),
              ]),
      ),
    );
  }

  Future<void> _sharing(BuildContext context, WidgetRef ref, Circle c, bool share) async {
    try {
      await Api.call((d) => d.patch('/circles/${c.id}/sharing/', data: {'share': share}));
      await ref.read(friendsProvider.notifier).refresh();
      if (context.mounted) showInfo(context, share ? tr('sharing_on') : tr('sharing_off'));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
