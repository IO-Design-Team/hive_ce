import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_storage_benchmark/database.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/target.dart';

const _largeTable = 'large_values';

final drift = Target.create(
  name: 'drift',
  openLarge: largeDatabase(
    open: (path) => _open('$path/values.db', _LargeValueDatabase.new),
    addAll: (db, values) => db.batch((batch) {
      for (final value in values) {
        batch.customStatement('INSERT INTO $_largeTable (value) VALUES (?)', [
          value,
        ]);
      }
    }),
    readAll: (db) async => [
      for (final row
          in await db.customSelect('SELECT value FROM $_largeTable').get())
        row.read<Uint8List>('value'),
    ],
    close: (db) => db.close(),
  ),
  open: (directory, {disableAutoCompaction = false}) =>
      _open('$directory/test_box.db', TestDatabase.new),
  openEncrypted: (directory) => _open(
    '$directory/test_box.db',
    TestDatabase.new,
    setup: _setupEncryption,
  ),
  put: (db, value) =>
      db.into(db.testModels).insertOnConflictUpdate(value.toInsertable()),
  putAll: (db, values) => db.batch(
    (batch) => batch.insertAllOnConflictUpdate(db.testModels, [
      for (final value in values) value.toInsertable(),
    ]),
  ),
  get: (db, key) => (db.select(
    db.testModels,
  )..where((row) => row.id.equals(key))).getSingleOrNull(),
  readAll: (db) => db.select(db.testModels).get(),
  deleteAll: (db, keys) => db.batch((batch) {
    for (var i = 0; i < keys.length; i += 500) {
      final end = i + 500 > keys.length ? keys.length : i + 500;
      final chunk = keys.sublist(i, end);
      batch.deleteWhere(db.testModels, (row) => row.id.isIn(chunk));
    }
  }),
  compact: (db) => db.customStatement('VACUUM'),
  close: (db) => db.close(),
);

Future<T> _open<T extends GeneratedDatabase>(
  String path,
  T Function(QueryExecutor executor) create, {
  DatabaseSetup? setup,
}) async {
  final db = create(
    NativeDatabase.createInBackground(File(path), setup: setup),
  );
  try {
    await db.executor.ensureOpen(db);
    return db;
  } catch (_) {
    await db.close();
    rethrow;
  }
}

void _setupEncryption(Database rawDb) {
  final rows = rawDb.select('PRAGMA cipher');
  final cipher = rows.isEmpty ? null : rows.first.values.first;
  if (cipher is! String || cipher.isEmpty) {
    throw StateError('SQLite3MultipleCiphers is not loaded');
  }
  rawDb
    ..execute("PRAGMA cipher = 'sqlcipher'")
    ..execute("PRAGMA key = \"x'$encryptionKeyHex'\"");
}

class _LargeValueDatabase extends GeneratedDatabase {
  _LargeValueDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) =>
        customStatement('CREATE TABLE $_largeTable (value BLOB NOT NULL)'),
  );
}
