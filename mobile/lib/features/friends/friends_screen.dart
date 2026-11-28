import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../core/ui.dart';
import '../history/history_screen.dart';
import 'add_friend_screen.dart';
import 'circles_screen.dart';

class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  Future<void> _act(BuildContext context, Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendsProvider);
    final live = ref.watch(liveProvider);
    final n = ref.read(friendsProvider.notifier);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('friends')),
          actions: [
            IconButton(
              tooltip: tr('circles'),
              icon: const Icon(Icons.group_work_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CirclesScreen())),
            ),
          ],
          bottom: TabBar(tabs: [
            Tab(text: tr('friends')),
            Tab(
              child: Badge(
                isLabelVisible: (async.valueOrNull ?? []).any((f) => f.isIncoming),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(tr('invites'))),
              ),
            ),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.person_add),
          label: Text(tr('add_friend')),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddFriendScreen())),
        ),
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(e.toString()),
              TextButton(onPressed: n.refresh, child: Text(tr('retry'))),
            ]),
          ),
          data: (list) {
            final friends = list.where((f) => f.isAccepted || f.isBlocked).toList();
            final invites = list.where((f) => f.status == 'pending').toList();
            return TabBarView(children: [
              RefreshIndicator(
                onRefresh: n.refresh,
                child: friends.isEmpty
                    ? ListView(children: [_Empty(text: tr('no_friends'))])
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: friends.length,
                        itemBuilder: (_, i) {
                          final f = friends[i];
                          final l = live[f.friend.id];
                          return ListTile(
                            leading: UserAvatar(user: f.friend, online: l?.isLive ?? false),
                            title: Text(f.friend.displayName),
                            subtitle: Text(f.isBlocked
                                ? tr('blocked')
                                : !f.theyShare
                                    ? tr('not_sharing')
                                    : l == null
                                        ? tr('no_location')
                                        : agoText(l.ts, live: l.isLive)),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (l != null) BatteryChip(level: l.battery, charging: l.charging),
                              PopupMenuButton<String>(
                                onSelected: (v) async {
                                  switch (v) {
                                    case 'history':
                                      Navigator.push(context,
                                          MaterialPageRoute(builder: (_) => HistoryScreen(user: f.friend)));
                                    case 'share_on':
                                      await _act(context, () => n.setSharing(f.id, true));
                                    case 'share_off':
                                      await _act(context, () => n.setSharing(f.id, false));
                                    case 'remove':
                                      if (await _confirm(context, tr('remove_friend_q')) && context.mounted) {
                                        await _act(context, () => n.remove(f.id));
                                      }
                                    case 'block':
                                      if (await _confirm(context, tr('block_q')) && context.mounted) {
                                        await _act(context, () => n.block(f.id));
                                      }
                                    case 'unblock':
                                      await _act(context, () => n.unblock(f.id));
                                  }
                                },
                                itemBuilder: (_) => f.isBlocked
                                    ? [PopupMenuItem(value: 'unblock', child: Text(tr('unblock')))]
                                    : [
                                        if (f.theyShare)
                                          PopupMenuItem(value: 'history', child: Text(tr('route_history'))),
                                        PopupMenuItem(
                                          value: f.iShare ? 'share_off' : 'share_on',
                                          child: Text(f.iShare ? tr('stop_sharing_with') : tr('start_sharing_with')),
                                        ),
                                        PopupMenuItem(value: 'remove', child: Text(tr('remove_friend'))),
                                        PopupMenuItem(value: 'block', child: Text(tr('block'))),
                                      ],
                              ),
                            ]),
                          );
                        },
                      ),
              ),
              RefreshIndicator(
                onRefresh: n.refresh,
                child: invites.isEmpty
                    ? ListView(children: [_Empty(text: tr('no_invites'))])
                    : ListView(children: [
                        for (final f in invites)
                          ListTile(
                            leading: UserAvatar(user: f.friend),
                            title: Text(f.friend.displayName),
                            subtitle: Text(f.isIncoming ? tr('wants_to_add_you') : tr('waiting_response')),
                            trailing: f.isIncoming
                                ? Row(mainAxisSize: MainAxisSize.min, children: [
                                    IconButton(
                                      tooltip: tr('decline'),
                                      icon: const Icon(Icons.close),
                                      onPressed: () => _act(context, () => n.decline(f.id)),
                                    ),
                                    IconButton.filled(
                                      tooltip: tr('accept'),
                                      icon: const Icon(Icons.check),
                                      onPressed: () => _accept(context, n, f),
                                    ),
                                  ])
                                : IconButton(
                                    tooltip: tr('cancel'),
                                    icon: const Icon(Icons.cancel_outlined),
                                    onPressed: () => _act(context, () => n.remove(f.id)),
                                  ),
                          ),
                      ]),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _accept(BuildContext context, FriendsNotifier n, Friendship f) async {
    final share = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('accept_invite')),
        content: Text(tr('accept_share_q', {'name': f.friend.displayName})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('only_view'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('share_both'))),
        ],
      ),
    );
    if (share == null || !context.mounted) return;
    await _act(context, () => n.accept(f.id, share: share));
  }
}

Future<bool> _confirm(BuildContext context, String text) async {
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('yes'))),
          ],
        ),
      ) ??
      false;
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(48),
        child: Column(children: [
          Icon(Icons.people_outline, size: 64, color: Theme.of(context).disabledColor),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ]),
      );
}
