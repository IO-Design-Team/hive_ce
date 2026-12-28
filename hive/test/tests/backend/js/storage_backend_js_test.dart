@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/js/native/storage_backend_js.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/change_notifier.dart';
import 'package:hive_ce/src/box/keystore.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:test/test.dart';
import 'package:web/web.dart';

import '../../frames.dart';

late final IDBDatabase _nullDatabase;
StorageBackendJs _getBackend({
  IDBDatabase? db,
  HiveCipher? cipher,
  TypeRegistry registry = TypeRegistryImpl.nullImpl,
}) {
  return StorageBackendJs(db ?? _nullDatabase, cipher, 'box', registry);
}

var _testId = 0;

String _uniqueName(String prefix) =>
    '$prefix-${DateTime.timestamp().millisecondsSinceEpoch}-${_testId++}';

Future<IDBDatabase> _openMultiStoreDb(
  String name,
  List<String> storeNames,
) async {
  late IDBDatabase db;
  for (var i = 0; i < storeNames.length; i++) {
    final request = window.self.indexedDB.open(name, i + 1);
    final storeName = storeNames[i];
    request.onupgradeneeded = (IDBVersionChangeEvent e) {
      final upgradeDb = (e.target as IDBOpenDBRequest).result as IDBDatabase;
      if (!upgradeDb.objectStoreNames.contains(storeName)) {
        upgradeDb.createObjectStore(storeName);
      }
    }.toJS;
    db = await request.asFuture<IDBDatabase>();
    if (i < storeNames.length - 1) {
      db.close();
    }
  }
  return db;
}

Future<IDBDatabase> _openDb([String name = 'testBox']) async {
  final request = window.self.indexedDB.open(name, 1);
  request.onupgradeneeded = (IDBVersionChangeEvent e) {
    final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
    if (!db.objectStoreNames.contains('box')) {
      db.createObjectStore('box');
    }
  }.toJS;
  return await request.asFuture<IDBDatabase>();
}

IDBObjectStore _getStore(IDBDatabase db) {
  return db.transaction('box'.toJS, 'readwrite').objectStore('box');
}

Future<IDBDatabase> _getDbWith(Map<String, Object?> content) async {
  final db = await _openDb();
  final store = _getStore(db);
  await store.clear().asFuture();
  content.forEach((k, v) => store.put(v.jsify(), k.toJS));
  return db;
}

class _TestStorageBackendJs extends StorageBackendJs {
  final void Function(IDBObjectStore store)? onGetWriteStore;
  final void Function(IDBObjectStore store)? onGetReadStore;

  _TestStorageBackendJs(
    IDBDatabase db, {
    this.onGetWriteStore,
    this.onGetReadStore,
  }) : super(db, null, 'box');

  @override
  IDBObjectStore getStore(bool write) {
    final store = super.getStore(write);
    if (write) {
      onGetWriteStore?.call(store);
    } else {
      onGetReadStore?.call(store);
    }
    return store;
  }
}

void main() async {
  _nullDatabase = await _openDb('nullTestBox');
  group('StorageBackendJs', () {
    test('.path', () {
      expect(_getBackend().path, null);
    });

    group('.encodeValue()', () {
      test('primitive', () {
        final values = [null, 17.25, true, 'hello'];
        final backend = _getBackend();
        for (final value in values) {
          expect(backend.encodeValue(Frame('key', value)).dartify(), value);
        }

        final bytes = Uint8List.fromList([1, 2, 3]);
        final buffer =
            backend.encodeValue(Frame('key', bytes)) as JSArrayBuffer;
        expect(Uint8List.view(buffer.toDart), [1, 2, 3]);
      });

      test('Uint8List views', () {
        final backend = _getBackend();
        final bytes = Uint8List.fromList([1, 2, 3]);
        final prefixedBuffer = Uint8List.fromList([0x90, 0xA9, 1, 2, 3]);

        for (final (view, expected) in [
          (Uint8List.sublistView(bytes, 1, 2), [2]),
          (Uint8List.sublistView(bytes, 0, 2), [1, 2]),
          (Uint8List.sublistView(bytes, 1, 1), <int>[]),
          // Buffer starts with signature, view does not
          (Uint8List.sublistView(prefixedBuffer, 2), [1, 2, 3]),
        ]) {
          final encoded =
              backend.encodeValue(Frame('key', view)) as JSArrayBuffer;
          expect(Uint8List.view(encoded.toDart), expected);
          expect(backend.decodeValue(encoded), expected);
        }

        // View starts with signature inside a larger buffer
        final innerPrefixBuffer = Uint8List.fromList([1, 2, 0x90, 0xA9, 3]);
        final prefixedView = Uint8List.sublistView(innerPrefixBuffer, 2);
        final prefixedEncoded =
            backend.encodeValue(Frame('key', prefixedView)) as JSArrayBuffer;
        expect(backend.decodeValue(prefixedEncoded), [0x90, 0xA9, 3]);
      });

      test('crypto', () {
        final backend =
            StorageBackendJs(_nullDatabase, testCipher, 'box', testRegistry);
        var i = 0;
        for (final frame in testFrames) {
          final buffer = backend.encodeValue(frame) as JSArrayBuffer;
          final bytes = Uint8List.view(buffer.toDart);
          expect(
            bytes.sublist(28),
            [0x90, 0xA9, ...frameValuesBytesEncrypted[i]].sublist(28),
          );
          i++;
        }
      });

      group('non primitive', () {
        test('map', () {
          final frame = Frame(0, {
            'key': Uint8List.fromList([1, 2, 3]),
            'otherKey': null,
          });
          final backend = StorageBackendJs(_nullDatabase, null, 'box');
          final encoded = Uint8List.view(
            (backend.encodeValue(frame) as JSArrayBuffer).toDart,
          );

          final writer = BinaryWriterImpl(TypeRegistryImpl.nullImpl)
            ..write(frame.value);
          expect(encoded, [0x90, 0xA9, ...writer.toBytes()]);
        });

        test('bytes which start with signature', () {
          final frame = Frame(0, Uint8List.fromList([0x90, 0xA9, 1, 2, 3]));
          final backend = _getBackend();
          final encoded = Uint8List.view(
            (backend.encodeValue(frame) as JSArrayBuffer).toDart,
          );

          final writer = BinaryWriterImpl(TypeRegistryImpl.nullImpl)
            ..write(frame.value);
          expect(encoded, [0x90, 0xA9, ...writer.toBytes()]);
        });
      });
    });

    group('.decodeValue()', () {
      test('primitive', () {
        final backend = _getBackend();
        expect(backend.decodeValue(null), null);
        expect(backend.decodeValue(11.toJS), 11);
        expect(backend.decodeValue(17.25.toJS), 17.25);
        expect(backend.decodeValue(true.toJS), true);
        expect(backend.decodeValue('hello'.toJS), 'hello');
        expect(backend.decodeValue([11, 12, 13].jsify()), [11, 12, 13]);
        expect(backend.decodeValue([17.25, 17.26].jsify()), [17.25, 17.26]);

        final bytes = Uint8List.fromList([1, 2, 3]);
        expect(backend.decodeValue(bytes.buffer.toJS), [1, 2, 3]);
      });

      test('crypto', () {
        final cipher = HiveAesCipher(Uint8List.fromList(List.filled(32, 1)));
        final backend = _getBackend(cipher: cipher, registry: testRegistry);
        var i = 0;
        for (final testFrame in testFrames) {
          final bytes = [0x90, 0xA9, ...frameValuesBytesEncrypted[i]];
          final value =
              backend.decodeValue(Uint8List.fromList(bytes).buffer.toJS);
          expect(value, testFrame.value);
          i++;
        }
      });

      test('non primitive', () {
        final backend = _getBackend(registry: testRegistry);
        for (final testFrame in testFrames) {
          final bytes = backend.encodeValue(testFrame);
          final value = backend.decodeValue(bytes);
          expect(value, testFrame.value);

          // Ensure int and List<int> are not decoded as doubles
          if (testFrame.value is! Uint8List &&
              (testFrame.value is int || testFrame.value is List<int>)) {
            expect(value.runtimeType, testFrame.value.runtimeType);
          }
        }
      });
    });

    test('.getKeys()', () async {
      final db = await _getDbWith({'key1': 1, 'key2': 2, 'key3': 3});
      final backend = _getBackend(db: db);

      expect(await backend.getKeys(), ['key1', 'key2', 'key3']);
    });

    test('.getValues()', () async {
      final db = await _getDbWith({'key1': 1, 'key2': null, 'key3': 3});
      final backend = _getBackend(db: db);

      expect(await backend.getValues(), [1, null, 3]);
    });

    group('.initialize()', () {
      test('not lazy', () async {
        final db = await _getDbWith({'key1': 1, 'key2': null, 'key3': 3});
        final backend = _getBackend(db: db);

        final keystore = Keystore.debug(notifier: ChangeNotifier());
        expect(
          await backend.initialize(
            TypeRegistryImpl.nullImpl,
            keystore,
            false,
          ),
          0,
        );
        expect(keystore.frames, [
          Frame('key1', 1),
          Frame('key2', null),
          Frame('key3', 3),
        ]);
      });

      test('lazy', () async {
        final db = await _getDbWith({'key1': 1, 'key2': null, 'key3': 3});
        final backend = _getBackend(db: db);

        final keystore = Keystore.debug(notifier: ChangeNotifier());
        expect(
          await backend.initialize(TypeRegistryImpl.nullImpl, keystore, true),
          0,
        );
        expect(keystore.frames, [
          Frame.lazy('key1'),
          Frame.lazy('key2'),
          Frame.lazy('key3'),
        ]);
      });

      test(
          'decodes integer and string keys and non-primitive values in a '
          'single read transaction', () async {
        final db = await _getDbWith({});
        final writer = _getBackend(db: db, registry: testRegistry);
        await writer.writeFrames([
          Frame(0, ['a', 'b']),
          Frame(42, {'nested': 123}),
          Frame('strKey', [1, 2, 3]),
          Frame('nullKey', null),
        ]);

        var readStoreCount = 0;
        final backend = _TestStorageBackendJs(
          db,
          onGetReadStore: (_) => readStoreCount++,
        );

        final keystore = Keystore.debug(notifier: ChangeNotifier());
        expect(
          await backend.initialize(testRegistry, keystore, false),
          0,
        );
        expect(readStoreCount, 1);
        expectFrames(keystore.frames, [
          Frame(0, ['a', 'b']),
          Frame(42, {'nested': 123}),
          Frame('nullKey', null),
          Frame('strKey', [1, 2, 3]),
        ]);
        expect(keystore.get(0)?.key, isA<int>());
        expect(keystore.get(42)?.key, isA<int>());
        expect(keystore.get(0)?.value, isA<List<String>>());
        expect(keystore.get(42)?.value, isA<Map<dynamic, dynamic>>());
        expect(keystore.get('strKey')?.value, isA<List<int>>());
      });
    });

    test('.readValue()', () async {
      final db = await _getDbWith({'key1': 1, 'key2': null, 'key3': 3});
      final backend = _getBackend(db: db);

      expect(await backend.readValue(Frame('key1', null)), 1);
      expect(await backend.readValue(Frame('key2', null)), null);
    });

    group('.writeFrames()', () {
      test('puts, deletes, and ignores empty batches', () async {
        final db = await _getDbWith({});
        final backend = _getBackend(db: db);

        final frames = [Frame('key1', 123), Frame('key2', null)];
        await backend.writeFrames(frames);
        expect(frames, [Frame('key1', 123), Frame('key2', null)]);
        expect(await backend.getKeys(), ['key1', 'key2']);

        await backend.writeFrames([]);
        expect(await backend.getKeys(), ['key1', 'key2']);

        await backend.writeFrames([
          Frame.deleted('key1'),
          Frame('key2', 'updated'),
          Frame(10, 100),
        ]);
        expect(await backend.getKeys(), [10, 'key2']);
        expect(await backend.getValues(), [100, 'updated']);
      });

      test('aborts transaction if encoding fails mid-batch', () async {
        final db = await _getDbWith({'existing': 'before'});
        final backend = _getBackend(db: db, registry: TypeRegistryImpl());

        await expectLater(
          backend.writeFrames([
            Frame('existing', 'after'),
            Frame('bad', Object()),
          ]),
          throwsA(isA<HiveError>()),
        );

        expect(await backend.getKeys(), ['existing']);
        expect(await backend.getValues(), ['before']);
      });

      test('submits writes immediately and completes them in FIFO order',
          () async {
        final db = await _getDbWith({});
        final events = <String>[];
        var txIndex = 0;
        final backend = _TestStorageBackendJs(
          db,
          onGetWriteStore: (store) {
            final id = ++txIndex;
            events.add('start:$id');
            store.transaction.addEventListener(
              'complete',
              (Event _) {
                events.add('complete:$id');
              }.toJS,
            );
          },
        );

        final f1 = backend.writeFrames([Frame('a', 1)]);
        final f2 = backend.clear();
        final f3 = backend.writeFrames([Frame('b', 2)]);
        expect(events, ['start:1', 'start:2', 'start:3']);
        await Future.wait([f1, f2, f3]);

        expect(
          events,
          [
            'start:1',
            'start:2',
            'start:3',
            'complete:1',
            'complete:2',
            'complete:3',
          ],
        );
        expect(await backend.getKeys(), ['b']);
        expect(await backend.getValues(), [2]);
      });

      test('captures mutable values and orders lazy reads after writes',
          () async {
        final backend = _getBackend(db: await _getDbWith({'key': 'before'}));
        final bytes = Uint8List.fromList([1, 2]);
        final list = [3, 4];
        final first = backend.writeFrames([Frame('key', bytes)]);
        final read = backend.readValue(Frame.lazy('key'));
        final second = backend.writeFrames([Frame('key', list)]);
        bytes.fillRange(0, bytes.length, 0);
        list.clear();
        await Future.wait([first, second]);
        expect(await read, [1, 2]);
        expect(await backend.readValue(Frame.lazy('key')), [3, 4]);
      });

      test('an encoding error cannot roll back an earlier pending put',
          () async {
        final box = await Hive.openBox(_uniqueName('rollback'));
        addTearDown(box.deleteFromDisk);
        final first = box.put('good', 1);
        await expectLater(box.put('bad', Object()), throwsA(isA<HiveError>()));
        await first;
        expect(box.toMap(), {'good': 1});
      });

      test('recovers write queue after a failing writeFrames call', () async {
        final db = await _getDbWith({'existing': 'before'});
        final backend = _getBackend(db: db, registry: TypeRegistryImpl());

        final failingWrite = backend.writeFrames([
          Frame('existing', 'after'),
          Frame('bad', Object()),
        ]);
        final queuedWrite = backend.writeFrames([Frame('next', 'ok')]);

        await expectLater(failingWrite, throwsA(isA<HiveError>()));
        await queuedWrite.timeout(const Duration(seconds: 5));

        await backend.writeFrames([Frame('after', 'also-ok')]).timeout(
          const Duration(seconds: 5),
        );

        expect(await backend.getKeys(), ['after', 'existing', 'next']);
        expect(await backend.getValues(), ['also-ok', 'before', 'ok']);
      });
    });

    test('.compact()', () async {
      final db = await _getDbWith({});
      final backend = _getBackend(db: db);
      expect(
        () async => await backend.compact({}),
        throwsUnsupportedError,
      );
    });

    group('.clear()', () {
      test('clears all keys', () async {
        final db = await _getDbWith({'key1': 1, 'key2': 2, 'key3': 3});
        final backend = _getBackend(db: db);
        await backend.clear();
        expect(await backend.getKeys(), []);
      });

      test('awaits transaction completion', () async {
        final db = await _getDbWith({'key1': 1, 'key2': 2, 'key3': 3});
        var completed = false;
        final backend = _TestStorageBackendJs(
          db,
          onGetWriteStore: (store) {
            store.transaction.addEventListener(
              'complete',
              (Event _) {
                completed = true;
              }.toJS,
            );
          },
        );

        await backend.clear();
        expect(completed, true);
        expect(await backend.getKeys(), []);
      });

      test('fails and preserves keys when transaction aborts', () async {
        final db = await _getDbWith({'key1': 1, 'key2': 2, 'key3': 3});
        final backend = _TestStorageBackendJs(
          db,
          onGetWriteStore: (store) {
            // Queue a request before clear() so its success handler can queue a
            // follow-up request that aborts the transaction after clear() runs.
            store.count().onsuccess = (Event _) {
              store.count().onsuccess = (Event _) {
                store.transaction.abort();
              }.toJS;
            }.toJS;
          },
        );

        await expectLater(backend.clear(), throwsStateError);
        expect(await backend.getKeys(), ['key1', 'key2', 'key3']);
      });
    });

    test('.close()', () async {
      final db = await _getDbWith({'key1': 1, 'key2': 2, 'key3': 3});
      final backend = _getBackend(db: db);
      await backend.close();

      await expectLater(() async => await backend.getKeys(), throwsA(anything));
    });

    group('.deleteFromDisk()', () {
      test('deletes only its own store in a multi-store DB and closes handles',
          () async {
        final dbName = _uniqueName('delete-multi');
        final db = await _openMultiStoreDb(dbName, ['box1', 'box2']);
        final box2 = StorageBackendJs(db, null, 'box2');
        await box2.writeFrames([Frame('key', 'value')]);

        final box1 = StorageBackendJs(db, null, 'box1');
        await box1.deleteFromDisk().timeout(const Duration(seconds: 5));

        final reopened = await window.self.indexedDB
            .open(dbName)
            .asFuture<IDBDatabase>()
            .timeout(const Duration(seconds: 5));
        expect(reopened.objectStoreNames.contains('box1'), isFalse);
        expect(reopened.objectStoreNames.contains('box2'), isTrue);
        expect(
          await StorageBackendJs(reopened, null, 'box2')
              .readValue(Frame('key', null)),
          'value',
        );
        final nextVersion = reopened.version + 1;
        reopened.close();

        final upgradeRequest = window.self.indexedDB.open(dbName, nextVersion);
        upgradeRequest.onupgradeneeded = (IDBVersionChangeEvent e) {
          final upgradeDb =
              (e.target as IDBOpenDBRequest).result as IDBDatabase;
          upgradeDb.createObjectStore('box3');
        }.toJS;
        final upgraded = await upgradeRequest
            .asFuture<IDBDatabase>()
            .timeout(const Duration(seconds: 5));
        expect(upgraded.objectStoreNames.contains('box3'), isTrue);
        upgraded.close();
      });

      test('deletes the entire database for a single-store DB', () async {
        final dbName = _uniqueName('delete-single');
        final db = await _openDb(dbName);
        final backend = StorageBackendJs(db, null, 'box');
        await backend.writeFrames([Frame('key', 'value')]);

        await backend.deleteFromDisk().timeout(const Duration(seconds: 5));

        var createdNewDb = false;
        final checkRequest = window.self.indexedDB.open(dbName);
        checkRequest.onupgradeneeded = (IDBVersionChangeEvent e) {
          createdNewDb = e.oldVersion == 0;
          (e.target as IDBOpenDBRequest).transaction?.abort();
        }.toJS;
        await expectLater(
          checkRequest
              .asFuture<IDBDatabase>()
              .timeout(const Duration(seconds: 5)),
          throwsA(anything),
        );
        expect(createdNewDb, isTrue);
      });
    });

    test('.flush() waits for pending writeFrames calls to complete', () async {
      final db = await _getDbWith({});
      var completedTransactions = 0;
      final backend = _TestStorageBackendJs(
        db,
        onGetWriteStore: (store) {
          store.transaction.addEventListener(
            'complete',
            (Event _) {
              completedTransactions++;
            }.toJS,
          );
        },
      );

      final firstWrite = backend.writeFrames([Frame('key1', 'v1')]);
      final secondWrite = backend.writeFrames([Frame('key2', 'v2')]);
      expect(completedTransactions, 0);

      await backend.flush();
      expect(completedTransactions, 2);

      await Future.wait([firstWrite, secondWrite]);
      expect(await backend.getKeys(), ['key1', 'key2']);
      expect(await backend.getValues(), ['v1', 'v2']);
    });
  });
}
