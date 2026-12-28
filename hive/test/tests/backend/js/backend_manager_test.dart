@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:hive_ce/src/backend/js/backend_manager.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:test/test.dart';
import 'package:web/web.dart';

Future<IDBDatabase> _openDb() {
  final request = window.self.indexedDB.open('testBox', 1);
  request.onupgradeneeded = (IDBVersionChangeEvent e) {
    final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
    if (!db.objectStoreNames.contains('box')) {
      db.createObjectStore('box');
    }
  }.toJS;
  return request.asFuture<IDBDatabase>();
}

var _testId = 0;

String _uniqueName(String prefix) =>
    '$prefix-${DateTime.timestamp().millisecondsSinceEpoch}-${_testId++}';

Future<void> _createDb(String name, {String? storeName}) async {
  final request = window.self.indexedDB.open(name, 1);
  if (storeName != null) {
    request.onupgradeneeded = (IDBVersionChangeEvent e) {
      final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
      db.createObjectStore(storeName);
    }.toJS;
  }
  final db = await request.asFuture<IDBDatabase>();
  db.close();
}

Future<void> _addObjectStore(String dbName, String storeName) async {
  final current =
      await window.self.indexedDB.open(dbName).asFuture<IDBDatabase>();
  final nextVersion = current.version + 1;
  current.close();
  final request = window.self.indexedDB.open(dbName, nextVersion);
  request.onupgradeneeded = (IDBVersionChangeEvent e) {
    final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
    db.createObjectStore(storeName);
  }.toJS;
  final db = await request.asFuture<IDBDatabase>();
  db.close();
}

Future<bool> _hasObjectStore(String dbName, String storeName) async {
  final db = await window.self.indexedDB.open(dbName).asFuture<IDBDatabase>();
  final contains = db.objectStoreNames.contains(storeName);
  db.close();
  return contains;
}

void main() {
  group('BackendManager', () {
    group('.open()', () {
      test('creates missing store and reopens database above version 1',
          () async {
        final backendManager = BackendManager.select();
        final boxName = _uniqueName('missingstore');
        await _createDb(boxName);

        final firstBackend = await backendManager
            .open(boxName, null, false, null, null, null)
            .timeout(const Duration(seconds: 5));
        await firstBackend.close();

        final backend = await backendManager
            .open(boxName, null, false, null, null, null)
            .timeout(const Duration(seconds: 5));
        await backend.close();

        expect(await _hasObjectStore(boxName, 'box'), isTrue);
      });
    });

    group('.boxExists()', () {
      test('returns true', () async {
        final backendManager = BackendManager.select();
        final db = await _openDb();
        db.close();
        expect(await backendManager.boxExists('testBox', null, null), isTrue);
      });

      test('returns false', () async {
        final backendManager = BackendManager.select();
        final boxName =
            'notexists-${DateTime.timestamp().millisecondsSinceEpoch}';
        expect(await backendManager.boxExists(boxName, null, null), isFalse);
      });

      test('returns true for a database above version 1', () async {
        final backendManager = BackendManager.select();
        final boxName = _uniqueName('upgradedbox');
        await _createDb(boxName);
        await _addObjectStore(boxName, 'box');

        expect(await backendManager.boxExists(boxName, null, null), isTrue);
      });

      test('returns false for a database without the box store', () async {
        final backendManager = BackendManager.select();
        final boxName = _uniqueName('emptydb');
        await _createDb(boxName);

        expect(await backendManager.boxExists(boxName, null, null), isFalse);
      });

      test('does not leave a database connection open', () async {
        final backendManager = BackendManager.select();
        final boxName = _uniqueName('closedbox');
        await _createDb(boxName, storeName: 'box');
        await backendManager.boxExists(boxName, null, null);

        await _addObjectStore(boxName, 'other')
            .timeout(const Duration(seconds: 5));

        expect(await _hasObjectStore(boxName, 'other'), isTrue);
      });
    });

    group('.deleteBox()', () {
      test(
          'deletes only the target store in a multi-box collection DB above '
          'version 1', () async {
        final backendManager = BackendManager.select();
        final collection = _uniqueName('collection');

        final box1 = await backendManager.open(
          'box1',
          null,
          false,
          null,
          null,
          collection,
        );
        await box1.writeFrames([Frame('k1', 'v1')]);
        await box1.close();

        final box2 = await backendManager.open(
          'box2',
          null,
          false,
          null,
          null,
          collection,
        );
        await box2.writeFrames([Frame('k2', 'v2')]);
        await box2.close();

        await backendManager
            .deleteBox('box1', null, collection)
            .timeout(const Duration(seconds: 5));

        expect(
          await backendManager.boxExists('box1', null, collection),
          isFalse,
        );
        expect(
          await backendManager.boxExists('box2', null, collection),
          isTrue,
        );

        final reopened = await backendManager
            .open('box2', null, false, null, null, collection)
            .timeout(const Duration(seconds: 5));
        expect(await reopened.readValue(Frame('k2', null)), 'v2');
        await reopened.close();

        await _addObjectStore(collection, 'box3')
            .timeout(const Duration(seconds: 5));
        expect(await _hasObjectStore(collection, 'box3'), isTrue);
      });

      test(
          'completes cleanly when deleting a non-existent store in a '
          'collection DB', () async {
        final backendManager = BackendManager.select();
        final collection = _uniqueName('missing-store-collection');
        await _createDb(collection, storeName: 'box1');
        await _addObjectStore(collection, 'box2');

        await backendManager
            .deleteBox('missing', null, collection)
            .timeout(const Duration(seconds: 5));

        expect(await _hasObjectStore(collection, 'box1'), isTrue);
        expect(await _hasObjectStore(collection, 'box2'), isTrue);

        await _addObjectStore(collection, 'box3')
            .timeout(const Duration(seconds: 5));
        expect(await _hasObjectStore(collection, 'box3'), isTrue);
      });

      test(
          'deletes the database and closes handles when deleting the last '
          'store in a collection DB', () async {
        final backendManager = BackendManager.select();
        final collection = _uniqueName('last-store-collection');
        await _createDb(collection);
        await _addObjectStore(collection, 'box1');

        await backendManager
            .deleteBox('box1', null, collection)
            .timeout(const Duration(seconds: 5));

        expect(
          await backendManager.boxExists('box1', null, collection),
          isFalse,
        );

        final backend = await backendManager
            .open('box2', null, false, null, null, collection)
            .timeout(const Duration(seconds: 5));
        await backend.close();

        final reopened = await window.self.indexedDB
            .open(collection)
            .asFuture<IDBDatabase>()
            .timeout(const Duration(seconds: 5));
        expect(reopened.version, 1);
        expect(reopened.objectStoreNames.contains('box2'), isTrue);
        reopened.close();

        await _addObjectStore(collection, 'box3')
            .timeout(const Duration(seconds: 5));
        expect(await _hasObjectStore(collection, 'box3'), isTrue);
      });
    });
  });
}
