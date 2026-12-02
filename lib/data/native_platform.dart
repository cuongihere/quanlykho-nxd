import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as mobile;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/models.dart';
import 'inventory_store.dart';

Future<InventoryStore> openInventoryStore() => SqliteInventoryStore.open();
TokenVault createTokenVault() => NativeTokenVault();

class NativeTokenVault implements TokenVault {
  static const _key = 'nxd_sync_device_token_v1';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  @override
  Future<String?> readToken() => _storage.read(key: _key);
  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: _key, value: token);
  @override
  Future<void> deleteToken() => _storage.delete(key: _key);
}

class SqliteInventoryStore implements InventoryStore {
  SqliteInventoryStore._(this._db);
  final Database _db;
  static Future<SqliteInventoryStore> open({String? path}) async {
    DatabaseFactory factory;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
    } else {
      factory = mobile.databaseFactory;
    }
    final location =
        path ??
        p.join(
          (await getApplicationSupportDirectory()).path,
          'nxd_inventory.sqlite3',
        );
    if (location != inMemoryDatabasePath) {
      await Directory(p.dirname(location)).create(recursive: true);
    }
    final db = await factory.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA synchronous = FULL');
        },
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE confirmed_entities (entity_key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE outbox (id TEXT PRIMARY KEY, position INTEGER NOT NULL, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE events (id TEXT PRIMARY KEY, position INTEGER NOT NULL, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    return SqliteInventoryStore._(db);
  }

  @override
  Future<LocalSnapshot> load() async {
    return _db.transaction((txn) async {
      final entities = await txn.query('confirmed_entities');
      final outbox = await txn.query('outbox', orderBy: 'position');
      final events = await txn.query('events', orderBy: 'position');
      final meta = await txn.query(
        'metadata',
        where: 'key = ?',
        whereArgs: ['state'],
      );
      final state = meta.isEmpty
          ? <String, dynamic>{}
          : jsonMap(jsonDecode(meta.first['value'] as String));
      return LocalSnapshot.fromJson({
        ...state,
        'confirmed': entities
            .map((e) => jsonDecode(e['payload'] as String))
            .toList(),
        'outbox': outbox
            .map((e) => jsonDecode(e['payload'] as String))
            .toList(),
        'events': events
            .map((e) => jsonDecode(e['payload'] as String))
            .toList(),
      });
    });
  }

  @override
  Future<void> save(LocalSnapshot snapshot) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      batch.delete('confirmed_entities');
      batch.delete('outbox');
      batch.delete('events');
      for (final e in snapshot.confirmed.values) {
        batch.insert('confirmed_entities', {
          'entity_key': e.key,
          'payload': jsonEncode(e.toJson()),
        });
      }
      for (var i = 0; i < snapshot.outbox.length; i++) {
        final e = snapshot.outbox[i];
        batch.insert('outbox', {
          'id': e.id,
          'position': i,
          'payload': jsonEncode(e.toJson()),
        });
      }
      for (var i = 0; i < snapshot.events.length; i++) {
        final e = snapshot.events[i];
        batch.insert('events', {
          'id': e.id,
          'position': i,
          'payload': jsonEncode(e.toJson()),
        });
      }
      batch.insert('metadata', {
        'key': 'state',
        'value': jsonEncode({
          'cursor': snapshot.cursor,
          'settings': snapshot.settings,
          'images': snapshot.images,
          'lastSync': snapshot.lastSync?.toUtc().toIso8601String(),
        }),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> close() => _db.close();
}
