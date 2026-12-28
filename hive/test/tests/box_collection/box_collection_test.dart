import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:test/test.dart';

import '../../util/is_browser/is_browser.dart';
import '../common.dart';
import 'package:meta/meta.dart';

Future<BoxCollection> _openCollection({bool withData = false}) async {
  final collection =
      await BoxCollection.open('MyFirstFluffyBox', {'cats', 'dogs'});
  // `BoxCollection.close` does not wait for its boxes to close on the VM
  addTearDown(() async {
    await Hive.close();
    collection.close();
  });
  if (withData) {
    final catsBox = await collection.openBox('cats');
    await catsBox.clear();
    await catsBox.put('fluffy', {'name': 'Fluffy', 'age': 4});
    await catsBox.put('loki', {'name': 'Loki', 'age': 2});
  }
  return collection;
}

void main() {
  final hive = Hive as HiveImpl;
  hive.registerAdapter(TestAdapter());

  // web: The indexed db name identifies the collection
  // other: The box name identifies the collection
  final expectedBoxName = isBrowser ? 'cats' : 'MyFirstFluffyBox_cats';

  tearDown(() {
    hive.homePath = null;
  });

  group('BoxCollection', () {
    group('.open', () {
      test('works', () async {
        final collection = await _openCollection();
        expect(collection.name, 'MyFirstFluffyBox');
        expect(collection.boxNames, {'cats', 'dogs'});
      });
      test(
        'initializes Hive',
        () async {
          await _openCollection();
          expect(hive.homePath, isNotNull);
        },
        skip: isBrowser,
      );
      test('does not reinitialize Hive', () async {
        hive.init('MYPATH');
        await _openCollection();
        expect(hive.homePath, 'MYPATH');
      });
      test('adds new boxes when reopening an existing collection', () async {
        final dir = isBrowser ? null : await getTempDir();
        final name =
            'UpgradeCollection-${DateTime.timestamp().millisecondsSinceEpoch}';

        final first = await BoxCollection.open(name, {'cats'}, path: dir?.path);
        final cats1 = await first.openBox<String>('cats');
        await cats1.put('fluffy', 'Fluffy');
        await Hive.close();
        first.close();

        final second = await BoxCollection.open(
          name,
          {'cats', 'birds'},
          path: dir?.path,
        );
        final cats2 = await second.openBox<String>('cats');
        final birds2 = await second.openBox<String>('birds');
        expect(await cats2.get('fluffy'), 'Fluffy');
        await birds2.put('kiwi', 'Kiwi');
        await Hive.close();
        second.close();

        final third = await BoxCollection.open(
          name,
          {'cats', 'birds'},
          path: dir?.path,
        );
        addTearDown(() async {
          await Hive.close();
          third.close();
        });
        final cats3 = await third.openBox<String>('cats');
        final birds3 = await third.openBox<String>('birds');
        expect(await cats3.get('fluffy'), 'Fluffy');
        expect(await birds3.get('kiwi'), 'Kiwi');
      });
    });
    test('.openBox', () async {
      final collection = await _openCollection();
      try {
        await collection.openBox('rabbits');
        throw Exception('BoxCollection.openBox did not throw');
      } catch (e) {
        // The test passed
      }
      final box1 = await collection.openBox('cats');
      expect(box1.name, expectedBoxName);
      final box2 = await collection.openBox('cats');
      expect(identical(box2, box1), isTrue);
    });

    test('.deleteFromDisk()', () async {
      final dir = isBrowser ? null : await getTempDir();
      final collection = await BoxCollection.open(
        'DeleteCollectionTest',
        {'cats'},
        path: dir?.path,
      );
      final box = await collection.openBox<String>('cats');
      final longKey = 'k' * 300;
      await box.put('fluffy', 'Fluffy');
      await box.put(longKey, 'Long');

      await collection.deleteFromDisk();
      if (!isBrowser) {
        expect(
          await hive.boxExists(
            'DeleteCollectionTest_cats',
            collection: 'DeleteCollectionTest',
          ),
          isFalse,
        );
        expect(
          await hive.boxExists('DeleteCollectionTest_bad_keys'),
          isFalse,
        );
      }

      final reopened = await BoxCollection.open(
        'DeleteCollectionTest',
        {'cats'},
        path: dir?.path,
      );
      addTearDown(() async {
        await Hive.close();
        reopened.close();
      });
      final reopenedBox = await reopened.openBox<String>('cats');
      expect(await reopenedBox.getAllKeys(), isEmpty);
    });

    for (final preload in [false, true]) {
      test(
        'deleting a closed collection preserves a standalone box, preload: $preload',
        () async {
          final dir = await getTempDir();
          hive.init(dir.path);
          addTearDown(hive.close);
          final collection = await BoxCollection.open('app', {'notes'});
          final box =
              await collection.openBox<String>('notes', preload: preload);
          await box.put('key', 'remove');
          await hive.close();

          final other = await hive.openBox<String>('app_notes');
          await other.put('key', 'keep');
          final fresh = await BoxCollection.open('app', {'notes'});
          await fresh.deleteFromDisk();
          expect(other.isOpen, isTrue);
          await other.close();
          final check = await hive.openBox<String>('app_notes');
          expect(check.get('key'), 'keep');
          await check.close();
          final reopened = await BoxCollection.open('app', {'notes'});
          final notes =
              await reopened.openBox<String>('notes', preload: preload);
          expect(await notes.get('key'), isNull);
        },
        skip: isBrowser,
      );

      test('.close() with a pending write, preload: $preload', () async {
        final collection = await _openCollection();
        final box = await collection.openBox<String>('cats', preload: preload);
        await box.clear();
        await box.put('fluffy', 'Fluffy');

        var writeDone = false;
        final write =
            box.put('loki', 'Loki').whenComplete(() => writeDone = true);
        // Let _getBox() resolve so the underlying box.put() starts before close
        await Future<void>.value();
        expect(writeDone, isFalse);

        // Wait on Hive.close() because BoxCollection.close() does not return a
        // future on the VM, and unawaited flush errors surface after close.
        final closed = Hive.close();
        collection.close();
        await write;
        await closed;
        await pumpEventQueue();

        final reopened = await _openCollection();
        final reopenedBox =
            await reopened.openBox<String>('cats', preload: preload);
        expect(await reopenedBox.get('loki'), 'Loki');
      });
    }

    test('.transaction', () async {
      final collection = await _openCollection();
      final catsBox = await collection.openBox('cats');
      await collection.transaction(() async {
        await catsBox.put('fluffy', {'name': 'Fluffy', 'age': 4});
        await catsBox.put('loki', {'name': 'Loki', 'age': 2});
      });
      expect(await catsBox.get('fluffy'), {'name': 'Fluffy', 'age': 4});
      expect(await catsBox.get('loki'), {'name': 'Loki', 'age': 2});
    });

    test('concurrent .transaction() calls do not interfere', () async {
      final collection = await _openCollection();
      final catsBox = await collection.openBox<String>('cats');
      await catsBox.clear();

      await Future.wait([
        collection.transaction(() async {
          await catsBox.put('a1', 'v1');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await catsBox.put('a2', 'v2');
        }),
        collection.transaction(() async {
          await catsBox.put('b1', 'v3');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await catsBox.put('b2', 'v4');
        }),
      ]);

      expect(await catsBox.get('a1'), 'v1');
      expect(await catsBox.get('a2'), 'v2');
      expect(await catsBox.get('b1'), 'v3');
      expect(await catsBox.get('b2'), 'v4');
    });
  });

  group('CollectionBox', () {
    test('.name', () async {
      final collection = await _openCollection();
      final box = await collection.openBox('cats');
      expect(box.name, expectedBoxName);
    });

    test('.boxCollection', () async {
      final collection = await _openCollection();
      final box = await collection.openBox('cats');
      expect(box.boxCollection, collection);
    });

    test('.getAllKeys()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      final keys = await box.getAllKeys();
      expect(keys, ['fluffy', 'loki']);
    });

    test('.getAllValues()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      final values = await box.getAllValues();
      expect(values, {
        'fluffy': {'name': 'Fluffy', 'age': 4},
        'loki': {'name': 'Loki', 'age': 2},
      });
    });

    for (final preload in [false, true]) {
      test('.getAllValues() decodes long keys, preload: $preload', () async {
        final collection = await _openCollection();
        final box = await collection.openBox<String>('cats', preload: preload);
        await box.clear();
        final longKey = 'k' * 300;
        await box.put(longKey, 'value');

        expect(await box.getAllKeys(), [longKey]);
        expect(await box.getAllValues(), {longKey: 'value'});
      });
    }

    test('.get()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      expect(await box.get('fluffy'), {'name': 'Fluffy', 'age': 4});
    });

    test('.getAll()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      final values = await box.getAll(['fluffy', 'loki']);
      expect(values, [
        {'name': 'Fluffy', 'age': 4},
        {'name': 'Loki', 'age': 2},
      ]);
    });

    test('.put()', () async {
      final collection = await _openCollection();
      final box = await collection.openBox('cats');
      await box.put('fluffy', {'name': 'Fluffy', 'age': 4});
      expect(await box.get('fluffy'), {'name': 'Fluffy', 'age': 4});
    });

    test('.put() deletes a null value', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox<dynamic>('cats');
      await box.put('fluffy', null);
      expect(await box.getAllKeys(), isNot(contains('fluffy')));
    });

    test('.delete()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      await box.delete('fluffy');
      expect(await box.get('fluffy'), null);
    });

    group('.deleteAll()', () {
      test('updates cache and persisted values', () async {
        final collection = await _openCollection(withData: true);
        final box = await collection.openBox('cats');
        await box.put('whiskers', {'name': 'Whiskers', 'age': 5});
        await box.getAllKeys();
        await box.get('fluffy');

        await box.deleteAll([]);
        expect(await box.getAllKeys(), ['fluffy', 'loki', 'whiskers']);

        await box.deleteAll(['fluffy', 'whiskers']);
        expect(await box.getAllKeys(), ['loki']);
        expect(await box.get('fluffy'), null);
        expect(await box.getAllValues(), {
          'loki': {'name': 'Loki', 'age': 2},
        });
      });

      test('inside transaction', () async {
        final collection = await _openCollection(withData: true);
        final box = await collection.openBox('cats');
        await box.getAllKeys();
        await box.get('fluffy');

        await collection.transaction(() async {
          await box.deleteAll(['fluffy', 'loki']);
        });

        expect(await box.getAllKeys(), []);
        expect(await box.get('fluffy'), null);
        expect(await box.getAllValues(), {});
      });
    });

    test('.clear()', () async {
      final collection = await _openCollection(withData: true);
      final box = await collection.openBox('cats');
      await box.clear();
      expect(await box.getAllKeys(), []);
    });

    test('json', () async {
      final collection = await _openCollection();
      final box = await collection.openBox('cats', fromJson: Test.fromJson);
      await box.put('json_test', testObject);
      expect(await box.get('json_test'), testObject);
    });

    test('primitives', () async {
      final collection = await _openCollection();
      final box = await collection.openBox('cats');

      const value = [
        null,
        1,
        2,
        [
          3,
          4,
          [5, 6, null],
        ],
        {
          'a': 1,
          'b': [2, 3],
          'c': {'d': 4, 'e': null},
        },
      ];

      await box.put('nested_test', value);
      expect(await box.get('nested_test'), value);
    });
  });
}

const testObject = Test(a: 1, b: 'test');

@immutable
class Test {
  final int a;
  final String b;

  const Test({required this.a, required this.b});

  factory Test.fromJson(Map<String, dynamic> json) =>
      Test(a: json['a'], b: json['b']);
  Map<String, dynamic> toJson() => {'a': a, 'b': b};
}

class TestAdapter extends TypeAdapter<Test> {
  @override
  final typeId = 0;

  @override
  Test read(BinaryReader reader) => testObject;

  @override
  void write(BinaryWriter writer, Test obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.a)
      ..writeByte(1)
      ..write(obj.b);
  }
}
