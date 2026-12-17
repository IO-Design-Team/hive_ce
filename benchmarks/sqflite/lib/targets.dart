import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

const _table = 'test_models';
const _largeTable = 'large_values';
var _verifiedCipher = false;

final sqflite = Target.create(
  name: 'sqflite',
  initialize: sqfliteFfiInit,
  openLarge: largeDatabase(
    open: (path) => databaseFactoryFfi.openDatabase(
      '$path/values.db',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) =>
            db.execute('CREATE TABLE $_largeTable (value BLOB NOT NULL)'),
      ),
    ),
    addAll: (db, values) =>
        _insertBatch(db, _largeTable, values.map((value) => {'value': value})),
    readAll: (db) async => [
      for (final row in await db.query(_largeTable)) row['value'] as Uint8List,
    ],
    close: (db) => db.close(),
  ),
  open: (directory, {disableAutoCompaction = false}) =>
      _openDatabase('$directory/test_box.db'),
  openEncrypted: (directory) =>
      _openDatabase('$directory/test_box.db', encrypted: true),
  put: (db, value) => db.insert(
    _table,
    _toRow(value),
    conflictAlgorithm: ConflictAlgorithm.replace,
  ),
  putAll: (db, values) => _insertBatch(
    db,
    _table,
    values.map(_toRow),
    conflictAlgorithm: ConflictAlgorithm.replace,
  ),
  get: (db, key) async {
    final rows = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  },
  readAll: (db) async => (await db.query(_table)).map(_fromRow).toList(),
  deleteAll: (db, keys) async {
    final batch = db.batch();
    for (var i = 0; i < keys.length; i += 500) {
      final end = i + 500 > keys.length ? keys.length : i + 500;
      final chunk = keys.sublist(i, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      batch.delete(_table, where: 'id IN ($placeholders)', whereArgs: chunk);
    }
    await batch.commit(noResult: true);
  },
  compact: (db) => db.execute('VACUUM'),
  close: (db) => db.close(),
);

Future<Database> _openDatabase(String path, {bool encrypted = false}) =>
    databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: encrypted
            ? (db) async {
                if (!_verifiedCipher) {
                  final rows = await db.rawQuery('PRAGMA cipher');
                  final cipher = rows.isEmpty ? null : rows.first.values.first;
                  if (cipher is! String || cipher.isEmpty) {
                    throw StateError('SQLite3MultipleCiphers is not loaded');
                  }
                  _verifiedCipher = true;
                }
                await db.execute("PRAGMA cipher = 'sqlcipher'");
                await db.execute("PRAGMA key = \"x'$encryptionKeyHex'\"");
              }
            : null,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE $_table (
            id TEXT PRIMARY KEY,
            sequence INTEGER NOT NULL,
            name TEXT NOT NULL,
            email TEXT NOT NULL,
            bio TEXT NOT NULL,
            score REAL NOT NULL,
            active INTEGER NOT NULL,
            createdAt INTEGER NOT NULL,
            tags TEXT NOT NULL,
            metadata TEXT NOT NULL
          )
        '''),
      ),
    );

Map<String, Object?> _toRow(TestModel model) => {
  'id': model.id,
  'sequence': model.sequence,
  'name': model.name,
  'email': model.email,
  'bio': model.bio,
  'score': model.score,
  'active': model.active ? 1 : 0,
  'createdAt': model.createdAt.microsecondsSinceEpoch,
  'tags': jsonEncode(model.tags),
  'metadata': jsonEncode(model.metadata),
};

TestModel _fromRow(Map<String, Object?> row) => TestModel(
  id: row['id'] as String,
  sequence: row['sequence'] as int,
  name: row['name'] as String,
  email: row['email'] as String,
  bio: row['bio'] as String,
  score: (row['score'] as num).toDouble(),
  active: row['active'] as int != 0,
  createdAt: DateTime.fromMicrosecondsSinceEpoch(
    row['createdAt'] as int,
    isUtc: true,
  ),
  tags: (jsonDecode(row['tags'] as String) as List).cast<String>(),
  metadata: (jsonDecode(row['metadata'] as String) as Map)
      .cast<String, String>(),
);

Future<void> _insertBatch(
  Database db,
  String table,
  Iterable<Map<String, Object?>> rows, {
  ConflictAlgorithm? conflictAlgorithm,
}) async {
  final batch = db.batch();
  for (final row in rows) {
    batch.insert(table, row, conflictAlgorithm: conflictAlgorithm);
  }
  await batch.commit(noResult: true);
}
