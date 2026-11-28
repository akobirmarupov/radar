import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Offline bufer: internet yo'q bo'lsa nuqtalar SQLite'da saqlanadi (TZ 3.3).
class LocationBuffer {
  static const maxRows = 20000;
  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'radar_buffer.db');
    _db = await openDatabase(path, version: 1, onCreate: (db, v) async {
      await db.execute(
          'CREATE TABLE points (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL, created INTEGER NOT NULL)');
    });
    return _db!;
  }

  Future<void> add(Map<String, dynamic> point) async {
    final d = await db;
    await d.insert('points', {'payload': jsonEncode(point), 'created': DateTime.now().millisecondsSinceEpoch});
    final count = Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM points')) ?? 0;
    if (count > maxRows) {
      await d.rawDelete(
          'DELETE FROM points WHERE id IN (SELECT id FROM points ORDER BY id ASC LIMIT ?)', [count - maxRows]);
    }
  }

  Future<List<(int, Map<String, dynamic>)>> take(int limit) async {
    final d = await db;
    final rows = await d.query('points', orderBy: 'id ASC', limit: limit);
    return rows
        .map((r) => (r['id'] as int, Map<String, dynamic>.from(jsonDecode(r['payload'] as String))))
        .toList();
  }

  Future<void> remove(List<int> ids) async {
    if (ids.isEmpty) return;
    final d = await db;
    await d.delete('points', where: 'id IN (${List.filled(ids.length, '?').join(',')})', whereArgs: ids);
  }

  Future<int> count() async {
    final d = await db;
    return Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM points')) ?? 0;
  }

  Future<void> clear() async => (await db).delete('points');
}
