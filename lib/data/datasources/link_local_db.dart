import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/platform/platform_io.dart';
import '../models/link_item.dart';

class LinkLocalDb {
  static const _dbName = 'link_vault.db';
  static const _dbVersion = 2;
  static const _table = 'links';
  static const _webStorageKey = 'link_vault_web_links_v1';

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final supportPath = await getAppSupportPath();
    final dbPath = p.join(supportPath ?? '', _dbName);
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
            sort_order INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_links_category ON $_table(category)');
        await db.execute(
          'CREATE INDEX idx_links_created ON $_table(created_at DESC)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE $_table ADD COLUMN sort_order INTEGER');
        }
      },
    );
    return _database!;
  }

  Future<List<LinkItem>> _loadWebLinks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_webStorageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final items = decoded
          .whereType<Map>()
          .map((m) => LinkItem.fromDbMap(Map<String, dynamic>.from(m)))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveWebLinks(List<LinkItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(items.map((e) => e.toDbMap()).toList());
    await prefs.setString(_webStorageKey, encoded);
  }

  Future<List<LinkItem>> getAllLinks() async {
    if (kIsWeb) {
      return _loadWebLinks();
    }
    final db = await database;
    final rows = await db.query(_table, orderBy: 'created_at DESC');
    return rows.map(LinkItem.fromDbMap).toList();
  }

  Future<void> insertLink(LinkItem item) async {
    if (kIsWeb) {
      final items = await _loadWebLinks();
      items.removeWhere((e) => e.id == item.id);
      items.add(item);
      await _saveWebLinks(items);
      return;
    }
    final db = await database;
    await db.insert(
      _table,
      item.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateLink(LinkItem item) async {
    if (kIsWeb) {
      await insertLink(item);
      return;
    }
    final db = await database;
    await db.update(
      _table,
      item.toDbMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> updateLinksBatch(List<LinkItem> updatedItems) async {
    if (updatedItems.isEmpty) return;
    if (kIsWeb) {
      final items = await _loadWebLinks();
      final byId = {for (final item in items) item.id: item};
      for (final updated in updatedItems) {
        byId[updated.id] = updated;
      }
      await _saveWebLinks(byId.values.toList());
      return;
    }
    final db = await database;
    final batch = db.batch();
    for (final item in updatedItems) {
      batch.update(
        _table,
        item.toDbMap(),
        where: 'id = ?',
        whereArgs: [item.id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteLink(String id) async {
    if (kIsWeb) {
      final items = await _loadWebLinks();
      items.removeWhere((e) => e.id == id);
      await _saveWebLinks(items);
      return;
    }
    final db = await database;
    await db.delete(
      _table,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
