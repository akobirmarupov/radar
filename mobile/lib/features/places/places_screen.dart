import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/ui.dart';
import 'place_edit_screen.dart';

final placesProvider = FutureProvider.autoDispose<List<Place>>((ref) async {
  final r = await Api.call((d) => d.get('/places/'));
  return (r.data as List).map((e) => Place.fromJson(Map<String, dynamic>.from(e))).toList();
});

const placeIcons = {
  'home': Icons.home,
  'school': Icons.school,
  'work': Icons.work,
  'sport': Icons.sports_soccer,
  'place': Icons.place,
};

class PlacesScreen extends ConsumerWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(placesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('places'))),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_location_alt),
        label: Text(tr('add_place')),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const PlaceEditScreen()));
          ref.invalidate(placesProvider);
        },
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
        data: (list) => list.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(tr('no_places'), textAlign: TextAlign.center),
                ),
              )
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(placesProvider),
                child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                  for (final p in list)
                    ListTile(
                      leading: CircleAvatar(child: Icon(placeIcons[p.icon] ?? Icons.place)),
                      title: Text(p.name),
                      subtitle: Text('${p.radiusM} m · ${tr('alerts_n', {'n': '${p.alerts.length}'})}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          try {
                            await Api.call((d) => d.delete('/places/${p.id}/'));
                            ref.invalidate(placesProvider);
                          } catch (e) {
                            if (context.mounted) showError(context, e);
                          }
                        },
                      ),
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => PlaceEditScreen(place: p)));
                        ref.invalidate(placesProvider);
                      },
                    ),
                ]),
              ),
      ),
    );
  }
}
