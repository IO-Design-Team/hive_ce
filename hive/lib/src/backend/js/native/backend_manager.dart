import 'dart:async';
import 'dart:js_interop';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/js/native/storage_backend_js.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/backend/storage_backend.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:web/web.dart';

/// Opens IndexedDB databases
class BackendManager implements BackendManagerInterface {
  /// The browser's IndexedDB factory
  IDBFactory get indexedDB => window.self.indexedDB;

  @override
  Future<StorageBackend> open(
    String name,
    String? path,
    bool crashRecovery,
    HiveCipher? cipher,
    int? keyCrc,
    String? collection,
  ) async {
    // compatibility for old store format
    final databaseName = collection ?? name;
    final objectStoreName = collection == null ? 'box' : name;

    final request = indexedDB.open(databaseName);
    request.onupgradeneeded = (IDBVersionChangeEvent e) {
      final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
      if (!db.objectStoreNames.contains(objectStoreName)) {
        db.createObjectStore(objectStoreName);
      }
    }.toJS;
    var db = await request.asFuture<IDBDatabase>();

    // in case the objectStore is not contained, re-open the db and
    // update version
    if (!db.objectStoreNames.contains(objectStoreName)) {
      Logger.i(
        'Creating objectStore $objectStoreName in database $databaseName...',
      );
      final nextVersion = db.version + 1;
      db.close();
      final request = indexedDB.open(databaseName, nextVersion);
      request.onupgradeneeded = (IDBVersionChangeEvent e) {
        final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
        if (!db.objectStoreNames.contains(objectStoreName)) {
          db.createObjectStore(objectStoreName);
        }
      }.toJS;
      db = await request.asFuture<IDBDatabase>();
    }

    Logger.i('Got object store $objectStoreName in database $databaseName.');

    return StorageBackendJs(db, cipher, objectStoreName);
  }

  @override
  Future<void> deleteBox(String name, String? path, String? collection) async {
    Logger.d('Delete $name // $collection from disk');

    // compatibility for old store format
    final databaseName = collection ?? name;
    final objectStoreName = collection == null ? 'box' : name;

    // directly deleting the entire DB if a non-collection Box
    if (collection == null) {
      await indexedDB.deleteDatabase(databaseName).asFuture();
    } else {
      final current =
          await indexedDB.open(databaseName).asFuture<IDBDatabase>();
      final hasStore = current.objectStoreNames.contains(objectStoreName);
      final nextVersion = current.version + 1;
      current.close();
      if (!hasStore) return;

      final request = indexedDB.open(databaseName, nextVersion);
      request.onupgradeneeded = (IDBVersionChangeEvent e) {
        final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
        if (db.objectStoreNames.contains(objectStoreName)) {
          db.deleteObjectStore(objectStoreName);
        }
      }.toJS;
      final db = await request.asFuture<IDBDatabase>();
      final isEmpty = db.objectStoreNames.length == 0;
      db.close();
      if (isEmpty) {
        await indexedDB.deleteDatabase(databaseName).asFuture();
      }
    }
  }

  @override
  Future<bool> boxExists(String name, String? path, String? collection) async {
    // compatibility for old store format
    final databaseName = collection ?? name;
    final objectStoreName = collection == null ? 'box' : name;
    // https://stackoverflow.com/a/17473952
    try {
      final request = indexedDB.open(databaseName);
      request.onupgradeneeded = (IDBVersionChangeEvent e) {
        final transaction = (e.target as IDBOpenDBRequest).transaction;
        if (transaction == null) {
          throw StateError('IDBOpenDBRequest has no transaction.');
        }
        transaction.abort();
      }.toJS;
      final db = await request.asFuture<IDBDatabase>();
      final exists = db.objectStoreNames.contains(objectStoreName);
      db.close();
      return exists;
    } catch (error) {
      return false;
    }
  }
}
