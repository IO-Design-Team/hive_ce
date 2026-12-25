@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/src/hive_impl.dart';
import 'package:test/test.dart';

import '../tests/common.dart';

void main() {
  group('compaction', () {
    test('compacts across a deleted gap larger than the read buffer', () async {
      final dir = await getTempDir();
      final hive = HiveImpl()..init(dir.path);
      addTearDown(hive.close);

      final boxName = generateBoxName();
      var box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );

      final largeLive = Uint8List.fromList(
        List.generate(100 * 1024, (i) => i & 0xff),
      );

      await box.put('start', 'first');
      await box.put('small_dead', 'x' * 100);
      await box.put('after_small_gap', 'second');
      await box.put('large_dead', Uint8List(128 * 1024));
      await box.put('after_large_gap', 'third');
      await box.put('large_live', largeLive);
      for (var i = 0; i < 3; i++) {
        await box.put('scattered_$i', 'value_$i');
      }

      await box.delete('small_dead');
      await box.delete('large_dead');

      final file = File(expectNotNull(box.path));
      final sizeBefore = await file.length();

      await box.compact();

      expect(await file.length(), lessThan(sizeBefore - 100 * 1024));

      void verifyContents() {
        expect(box.get('start'), 'first');
        expect(box.get('after_small_gap'), 'second');
        expect(box.get('after_large_gap'), 'third');
        expect(box.get('large_live'), largeLive);
        for (var i = 0; i < 3; i++) {
          expect(box.get('scattered_$i'), 'value_$i');
        }
        expect(box.containsKey('small_dead'), false);
        expect(box.containsKey('large_dead'), false);
      }

      verifyContents();

      await box.close();
      box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );
      verifyContents();
    });

    test(
      'throws Unexpected EOF when a deleted gap seek target is past EOF',
      () async {
        final dir = await getTempDir();
        final hive = HiveImpl()..init(dir.path);
        addTearDown(hive.close);

        final box = await hive.openBox<dynamic>(
          generateBoxName(),
          compactionStrategy: (entries, deletedEntries) => false,
          crashRecovery: false,
        );
        await box.put('a', 'first');
        await box.put('dead', Uint8List(128 * 1024));
        await box.delete('dead');
        await box.put('b', 'last');

        final file = File(expectNotNull(box.path));
        final raf = await file.open(mode: FileMode.writeOnlyAppend);
        try {
          await raf.truncate(64 * 1024);
        } finally {
          await raf.close();
        }

        await expectLater(box.compact, throwsHiveError(['unexpected eof']));
      },
    );

    test('can compact again after a failed compaction', () async {
      final dir = await getTempDir();
      final hive = HiveImpl()..init(dir.path);
      addTearDown(hive.close);

      final box = await hive.openBox<dynamic>(
        generateBoxName(),
        compactionStrategy: (entries, deletedEntries) => false,
      );
      await box.put('dead', Uint8List(128 * 1024));
      await box.delete('dead');
      await box.put('live', 'value');

      final file = File(expectNotNull(box.path));
      final sizeBefore = await file.length();

      // Make it impossible to create the compacted file
      final blocker = Directory('${file.path}c');
      await blocker.create();
      await expectLater(box.compact, throwsA(isA<FileSystemException>()));
      expect(await file.length(), sizeBefore);
      await blocker.delete();

      await box.compact();
      expect(await file.length(), lessThan(sizeBefore - 100 * 1024));
      expect(box.get('live'), 'value');
    });

    test(
      'preserves committed entries when writes are queued during compaction',
      () async {
        final dir = await getTempDir();
        final hive = HiveImpl()..init(dir.path);
        addTearDown(hive.close);

        final boxName = generateBoxName();
        var box = await hive.openBox<dynamic>(
          boxName,
          compactionStrategy: (entries, deletedEntries) => false,
          crashRecovery: false,
        );
        await box.put('kept', 'v0');
        await box.put('failed_overwrite', 'v0');
        await box.put('overwrite', 'v0');
        await box.put('delete', 'v0');
        await box.put('dead', 'dead');
        await box.delete('dead');

        final compactFuture = box.compact();
        final failedOverwrite = expectLater(
          box.put('failed_overwrite', Object()),
          throwsHiveError(['unknown type']),
        );
        final overwriteFuture = box.put('overwrite', 'v1');
        final deleteFuture = box.delete('delete');
        final addFuture = box.put('added', 'v1');

        await compactFuture;
        await failedOverwrite;
        await Future.wait([overwriteFuture, deleteFuture, addFuture]);

        // Re-compact to verify restored frames have valid updated offsets
        await box.put('dead2', 'dead2');
        await box.delete('dead2');
        await box.compact();

        await box.close();
        box = await hive.openBox<dynamic>(
          boxName,
          compactionStrategy: (entries, deletedEntries) => false,
          crashRecovery: false,
        );
        expect(box.get('kept'), 'v0');
        expect(box.get('failed_overwrite'), 'v0');
        expect(box.get('overwrite'), 'v1');
        expect(box.containsKey('delete'), false);
        expect(box.get('added'), 'v1');
      },
    );

    test('ignores frames replaced by writes queued during a clear', () async {
      final dir = await getTempDir();
      final hive = HiveImpl()..init(dir.path);
      addTearDown(hive.close);

      final boxName = generateBoxName();
      var box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );
      await box.put('key', 'v0');
      await box.put('dead', 'dead');
      await box.delete('dead');

      // The put captures the pre-clear frame for 'key', whose offset is
      // invalid once the clear truncates the file
      final clearFuture = box.clear();
      final compactFuture = box.compact();
      final putFuture = box.put('key', 'v1');
      await Future.wait([clearFuture, compactFuture, putFuture]);

      expect(box.get('key'), 'v1');

      await box.close();
      box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );
      expect(box.get('key'), 'v1');
    });

    test('keeps writes queued during a clear', () async {
      final dir = await getTempDir();
      final hive = HiveImpl()..init(dir.path);
      addTearDown(hive.close);

      final boxName = generateBoxName();
      var box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );
      await box.addAll(['old0', 'old1']);
      await box.put('key', 'old');

      final deletedKeys = [];
      final subscription = box.watch().listen((event) {
        if (event.deleted) deletedKeys.add(event.key);
      });

      final clearFuture = box.clear();
      final addFuture = box.add('added');
      final putFuture = box.put('key', 'valid');
      // Rolls back to the queued 'valid' write, not the cleared value
      final failedPut = expectLater(
        box.put('key', Object()),
        throwsHiveError(['unknown type']),
      );

      expect(await clearFuture, 3);
      expect(await addFuture, 2);
      await putFuture;
      await failedPut;
      expect(await box.add('next'), 3);

      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      expect(deletedKeys, unorderedEquals([0, 1]));

      final expected = {2: 'added', 'key': 'valid', 3: 'next'};
      expect(box.toMap(), expected);

      await box.close();
      box = await hive.openBox<dynamic>(
        boxName,
        compactionStrategy: (entries, deletedEntries) => false,
        crashRecovery: false,
      );
      expect(box.toMap(), expected);
    });
  });
}
