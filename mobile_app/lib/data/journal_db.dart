import 'package:sqflite/sqflite.dart';

import 'models/dream_models.dart';

/// Yazılabilir kişisel rüya günlüğü (`user_dream_journal.sqlite`) yöneticisi.
class JournalDatabase {
  JournalDatabase._(this._db);

  final Database _db;

  static Future<JournalDatabase> open(String dbPath) async {
    final db = await openDatabase(
      dbPath,
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE journal_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at TEXT NOT NULL,
            title TEXT NOT NULL,
            dream_text TEXT NOT NULL,
            embedding_blob BLOB NOT NULL,
            x REAL NOT NULL,
            y REAL NOT NULL,
            z REAL NOT NULL,
            topic_id INTEGER NOT NULL,
            emotions_json TEXT NOT NULL,
            best_twin_dream_id INTEGER NOT NULL,
            match_percent REAL NOT NULL,
            active_filter_note TEXT
          )
        ''');
      },
    );
    return JournalDatabase._(db);
  }

  Future<int> insertEntry(JournalEntry entry) {
    return _db.insert('journal_entries', entry.toDbMap());
  }

  Future<List<JournalEntry>> getAllEntries() async {
    final rows = await _db.query(
      'journal_entries',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(JournalEntry.fromDbMap).toList();
  }

  Future<void> deleteEntry(int id) async {
    await _db.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAll() async {
    await _db.delete('journal_entries');
  }

  Future<void> close() => _db.close();
}
