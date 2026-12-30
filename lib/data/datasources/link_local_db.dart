import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/link_item.dart';

class LinkLocalDb {
  static const _dbName = 'link_vault.db';
  static const _dbVersion = 1;
  static const _table = 'links';

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final supportDir = await getApplicationSupportDirectory();
    final dbPath = p.join(supportDir.path, _dbName);
    _database = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id TEXT PRIMARY KEY,
            url TEXT NOT NULL,
            title TEXT NOT NULL,
            description TEXT NOT NULL,
            category TEXT NOT NULL,
            tags TEXT NOT NULL,
            thumbnail_url TEXT,
            thumbnail_local_path TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_links_category ON $_table(category)');
        await db.execute('CREATE INDEX idx_links_created ON $_table(created_at DESC)');
      },
    );
    return _database!;
  }

  Future<List<LinkItem>> getAllLinks() async {
    final db = await database;
    final rows = await db.query(_table, orderBy: 'created_at DESC');
    return rows.map(LinkItem.fromDbMap).toList();
  }

  Future<void> insertLink(LinkItem item) async {
    final db = await database;
    await db.insert(
      _table,
      item.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateLink(LinkItem item) async {
    final db = await database;
    await db.update(
      _table,
      item.toDbMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteLink(String id) async {
    final db = await database;
    await db.delete(
      _table,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
