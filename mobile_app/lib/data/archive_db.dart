import 'package:sqflite/sqflite.dart';

import 'models/dream_models.dart';

/// Salt-okunur `dreams_archive.sqlite` veritabanı yöneticisi.
class ArchiveDatabase {
  ArchiveDatabase._(this._db);

  final Database _db;

  static Future<ArchiveDatabase> open(String dbPath) async {
    final db = await openDatabase(
      dbPath,
      readOnly: true,
      singleInstance: false,
    );
    return ArchiveDatabase._(db);
  }

  Future<int> countDreams() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS cnt FROM dreams');
    if (rows.isEmpty) return 0;
    return (rows.first['cnt'] as num?)?.toInt() ?? 0;
  }

  Future<DreamRecord?> getDreamById(int id) async {
    final rows = await _db.query(
      'dreams',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DreamRecord.fromMap(rows.first);
  }

  Future<List<DreamRecord>> getDreamsByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    final rows = await _db.query(
      'dreams',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
    final byId = <int, DreamRecord>{
      for (final row in rows) (row['id'] as num).toInt(): DreamRecord.fromMap(row),
    };
    return [
      for (final id in ids)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  Future<void> close() => _db.close();
}
