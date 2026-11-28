import 'dart:async';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/storage_backend.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/box_impl.dart';
import 'package:hive_ce/src/box/change_notifier.dart';
import 'package:hive_ce/src/box/keystore.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import '../common.dart';
import '../mocks.dart';

BoxImpl _getBox({
  String? name,
  HiveImpl? hive,
  Keystore? keystore,
  CompactionStrategy? cStrategy,
  StorageBackend? backend,
}) {
  final box = BoxImpl(
    hive ?? HiveImpl(),
    name ?? 'testBox',
    null,
    cStrategy ?? (total, deleted) => false,
    backend ?? MockStorageBackend(),
  );
  box.keystore = keystore ?? Keystore(box, ChangeNotifier(), null);
  return box;
}

void main() {
  group('BoxImpl', () {
    test('.values', () {
      final keystore = Keystore.debug(
        frames: [
          Frame(0, 123),
          Frame('key1', 'value1'),
          Frame(1, null),
        ],
      );
      final box = _getBox(keystore: keystore);

      expect(box.values, [123, null, 'value1']);
    });

    test('.valuesBetween()', () {
      final keystore = Keystore.debug(
        frames: [
          Frame(0, 0),
          Frame(1, 1),
          Frame('0', 2),
          Frame('1', 3),
        ],
      );
      final box = _getBox(keystore: keystore);

      expect(box.valuesBetween(startKey: 1, endKey: '0'), [1, 2]);
    });

    group('.get()', () {
      test('returns defaultValue if key does not exist', () {
        final backend = MockStorageBackend();
        final box = _getBox(backend: backend);

        expect(box.get('someKey'), null);
        expect(box.get('otherKey', defaultValue: -12), -12);
        verifyZeroInteractions(backend);
      });

      test('returns cached value if it exists', () {
        final backend = MockStorageBackend();
        final box = _getBox(
          backend: backend,
          keystore: Keystore.debug(
            frames: [
              Frame('testKey', 'testVal'),
              Frame(123, 456),
            ],
          ),
        );

        expect(box.get('testKey'), 'testVal');
        expect(box.get(123), 456);
        verifyZeroInteractions(backend);
      });
    });

    test('.getAt() returns value at given index', () {
      final keystore =
          Keystore.debug(frames: [Frame(0, 'zero'), Frame('a', 'A')]);
      final box = _getBox(keystore: keystore);

      expect(box.getAt(0), 'zero');
      expect(box.getAt(1), 'A');
    });

    group('.putAll()', () {
      test('values', () async {
        final frames = <Frame>[
          Frame('key1', 'value1'),
          Frame('key2', 'value2'),
        ];
        final keystoreFrames = <Frame>[Frame('keystoreFrames', 123)];

        final backend = MockStorageBackend();
        final keystore = MockKeystore();
        when(() => keystore.frames).thenReturn(keystoreFrames);
        when(() => keystore.beginTransaction(any())).thenReturn(true);
        returnFutureVoid(when(() => backend.writeFrames(frames)));
        returnFutureVoid(when(() => backend.compact(keystoreFrames)));
        when(() => backend.supportsCompaction).thenReturn(true);
        when(() => keystore.length).thenReturn(-1);
        when(() => keystore.deletedEntries).thenReturn(-1);

        final box = _getBox(
          keystore: keystore,
          backend: backend,
          cStrategy: (a, b) => true,
        );

        await box.putAll({'key1': 'value1', 'key2': 'value2'});
        verifyInOrder([
          () => keystore.beginTransaction(frames),
          () => backend.writeFrames(frames),
          keystore.commitTransaction,
          () => backend.compact([Frame('keystoreFrames', 123)]),
        ]);
      });

      test('does nothing if no frames are provided', () async {
        final backend = MockStorageBackend();
        final keystore = MockKeystore();
        when(() => keystore.beginTransaction([])).thenReturn(false);

        final box = _getBox(backend: backend, keystore: keystore);

        await box.putAll({});
        verify(() => keystore.beginTransaction([]));
        verifyZeroInteractions(backend);
      });

      test('handles exceptions', () async {
        final backend = MockStorageBackend();
        final keystore = MockKeystore();

        when(() => backend.writeFrames(any())).thenThrow('Some error');
        when(() => keystore.beginTransaction(any())).thenReturn(true);

        final box = _getBox(backend: backend, keystore: keystore);

        await expectLater(
          () async => await box.putAll({'key1': 'value1', 'key2': 'value2'}),
          throwsA(anything),
        );
        final frames = [Frame('key1', 'value1'), Frame('key2', 'value2')];
        verifyInOrder([
          () => keystore.beginTransaction(frames),
          () => backend.writeFrames(frames),
          keystore.cancelTransaction,
        ]);
      });
    });

    group('.deleteAll()', () {
      test('do nothing when deleting non existing keys', () async {
        final frames = <Frame>[];

        final backend = MockStorageBackend();
        final keystore = MockKeystore();
        final box = _getBox(backend: backend, keystore: keystore);
        when(() => keystore.frames).thenReturn(frames);
        when(() => keystore.containsKey(any())).thenReturn(false);
        returnFutureVoid(when(() => backend.compact(frames)));
        when(() => keystore.beginTransaction(frames)).thenReturn(false);

        await box.deleteAll(['key1', 'key2', 'key3']);
        verifyZeroInteractions(backend);
      });

      test('delete keys', () async {
        final frames = [Frame.deleted('key1'), Frame.deleted('key2')];

        final backend = MockStorageBackend();
        final keystore = MockKeystore();
        when(() => backend.supportsCompaction).thenReturn(true);
        when(() => keystore.beginTransaction(any())).thenReturn(true);
        returnFutureVoid(when(() => backend.writeFrames(frames)));
        when(() => keystore.containsKey(any())).thenReturn(true);
        when(() => keystore.length).thenReturn(-1);
        when(() => keystore.deletedEntries).thenReturn(-1);
        when(() => keystore.frames).thenReturn(frames);
        returnFutureVoid(when(() => backend.compact(frames)));

        final box = _getBox(
          backend: backend,
          keystore: keystore,
          cStrategy: (a, b) => true,
        );

        await box.deleteAll(['key1', 'key2']);
        verifyInOrder([
          () => keystore.containsKey('key1'),
          () => keystore.containsKey('key2'),
          () => keystore.beginTransaction(frames),
          () => backend.writeFrames(frames),
          keystore.commitTransaction,
          () => backend.compact(any()),
        ]);
      });
    });

    test('.toMap()', () {
      final box = _getBox(
        keystore: Keystore.debug(
          frames: [
            Frame('key1', 1),
            Frame('key2', 2),
            Frame('key4', 444),
          ],
        ),
      );
      expect(box.toMap(), {'key1': 1, 'key2': 2, 'key4': 444});
    });

    group('.clear()', () {
      test('clears keystore transactionally and backend', () async {
        final backend = MockStorageBackend();
        final keystore = MockKeystore();

        when(keystore.beginClearTransaction).thenReturn(2);
        returnFutureVoid(when(backend.clear));

        final box = _getBox(backend: backend, keystore: keystore);

        expect(await box.clear(), 2);
        verifyInOrder([
          keystore.beginClearTransaction,
          backend.clear,
          keystore.commitTransaction,
        ]);
      });

      test('cancels transaction and rethrows on backend error', () async {
        final backend = MockStorageBackend();
        final keystore = MockKeystore();

        when(keystore.beginClearTransaction).thenReturn(2);
        when(backend.clear).thenThrow('clear failed');

        final box = _getBox(backend: backend, keystore: keystore);

        await expectLater(box.clear, throwsA('clear failed'));
        verifyInOrder([
          keystore.beginClearTransaction,
          backend.clear,
          keystore.cancelTransaction,
        ]);
        verifyNever(keystore.commitTransaction);
      });

      test('throws if box is closed', () async {
        final backend = MockStorageBackend();
        returnFutureVoid(when(backend.close));

        final box = _getBox(backend: backend);
        await box.close();
        expect(box.clear, throwsHiveError(['closed']));
      });

      test('preserves concurrent put issued while clear is in flight',
          () async {
        final backend = MockStorageBackend();
        final clearCompleter = Completer<void>();
        final writeCompleter = Completer<void>();
        when(backend.clear).thenAnswer((_) => clearCompleter.future);
        when(() => backend.writeFrames(any()))
            .thenAnswer((_) => writeCompleter.future);

        final box = _getBox(
          backend: backend,
          keystore: Keystore.debug(frames: [Frame('old', 'v0')]),
        );

        final clearFuture = box.clear();
        final putFuture = box.put('x', 'v');

        expect(box.get('old'), null);
        expect(box.get('x'), 'v');

        clearCompleter.complete();
        await clearFuture;
        expect(box.get('x'), 'v');

        writeCompleter.complete();
        await putFuture;
        expect(box.toMap(), {'x': 'v'});
      });

      test('handles failure of concurrent clear or put properly', () async {
        // Case 1: clear fails while put succeeds -> old entries + 'x' survive.
        final backend1 = MockStorageBackend();
        final clear1 = Completer<void>();
        final write1 = Completer<void>();
        when(backend1.clear).thenAnswer((_) => clear1.future);
        when(() => backend1.writeFrames(any()))
            .thenAnswer((_) => write1.future);

        final box1 = _getBox(
          backend: backend1,
          keystore: Keystore.debug(frames: [Frame('old', 'v0')]),
        );
        final clearFuture1 = expectLater(box1.clear(), throwsA('clear err'));
        final putFuture1 = box1.put('x', 'v');

        clear1.completeError('clear err');
        await clearFuture1;
        write1.complete();
        await putFuture1;
        expect(box1.toMap(), {'old': 'v0', 'x': 'v'});

        // Case 2: clear succeeds while put fails -> box ends empty.
        final backend2 = MockStorageBackend();
        final clear2 = Completer<void>();
        final write2 = Completer<void>();
        when(backend2.clear).thenAnswer((_) => clear2.future);
        when(() => backend2.writeFrames(any()))
            .thenAnswer((_) => write2.future);

        final box2 = _getBox(
          backend: backend2,
          keystore: Keystore.debug(frames: [Frame('old', 'v0')]),
        );
        final clearFuture2 = box2.clear();
        final putFuture2 = expectLater(box2.put('x', 'v'), throwsA('put err'));

        clear2.complete();
        await clearFuture2;
        write2.completeError('put err');
        await putFuture2;
        expect(box2.toMap(), isEmpty);
      });
    });

    test('deletes all entries when deleting while iterating keys', () async {
      final backend = MockStorageBackend();
      returnFutureVoid(when(() => backend.writeFrames(any())));

      final box = _getBox(backend: backend);
      await box.putAll({for (var i = 0; i < 200; i++) i: 'v$i'});

      for (final key in box.keys) {
        await box.delete(key);
      }

      expect(box.isEmpty, isTrue);
    });
  });
}
