@TestOn('vm')
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/storage_backend_memory.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/box/box_impl.dart';
import 'package:hive_ce/src/box/lazy_box_impl.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/handler/isolated_box_handler.dart';
import 'package:hive_ce/src/isolate/isolate_transfer.dart';
import 'package:isolate_channel/isolate_channel.dart';
import 'package:test/test.dart';

Object _packValues(TypeRegistry registry, Iterable<Object?> values) {
  final writer = BinaryWriterImpl(registry);
  for (final value in values) {
    writer.writeLengthPrefixed(value);
  }
  return wrapBytes(writer.toBytes());
}

Object? _decodeValue(TypeRegistry registry, Uint8List bytes) {
  return BinaryReaderImpl(bytes, registry).read();
}

void main() {
  group('IsolatedBoxHandler', () {
    late HiveImpl hive;
    late IsolateConnection connection;

    setUp(() {
      hive = HiveImpl();
      connection = IsolateConnection(
        receive: const Stream<Object?>.empty(),
        close: () {},
      );
    });

    tearDown(() async {
      await hive.close();
      connection.close();
    });

    BoxImpl<Uint8List> createBox(String name) {
      return BoxImpl<Uint8List>(
        hive,
        name,
        null,
        (_, __) => false,
        StorageBackendMemory(Uint8List(0), null, null),
        isolated: true,
      );
    }

    LazyBoxImpl<Uint8List> createLazyBox(String name) {
      return LazyBoxImpl<Uint8List>(
        hive,
        name,
        null,
        (_, __) => false,
        StorageBackendMemory(Uint8List(0), null, null),
        isolated: true,
      );
    }

    test('detaches surviving non-lazy putAll entry from large batch buffer',
        () async {
      final box = createBox('large_batch');
      addTearDown(box.close);
      final handler = IsolatedBoxHandler(box, connection);

      final payload = Uint8List.fromList(List.generate(1000, (i) => i & 0xff));
      final keys = [for (var i = 0; i < 1000; i++) 'k$i'];
      final values = List.filled(1000, payload);

      await handler.call(
        IsolateMethodCall('box_large_batch', 'putAll', {
          'keys': keys,
          'values': _packValues(hive, values),
        }),
      );

      await handler.call(
        IsolateMethodCall('box_large_batch', 'deleteAll', {
          'keys': keys.sublist(1),
        }),
      );

      final stored = box.get('k0') as Uint8List;
      expect(stored.buffer.lengthInBytes, stored.length);
      expect(_decodeValue(hive, stored), payload);
    });

    test('detaches surviving non-lazy putAll entry from small batch buffer',
        () async {
      final box = createBox('small_batch');
      addTearDown(box.close);
      final handler = IsolatedBoxHandler(box, connection);

      final payload = Uint8List.fromList(List.generate(80, (i) => i & 0xff));
      final keys = [for (var i = 0; i < 40; i++) 'k$i'];
      final values = List.filled(40, payload);

      await handler.call(
        IsolateMethodCall('box_small_batch', 'putAll', {
          'keys': keys,
          'values': _packValues(hive, values),
        }),
      );

      await handler.call(
        IsolateMethodCall('box_small_batch', 'deleteAll', {
          'keys': keys.sublist(1),
        }),
      );

      final stored = box.get('k0') as Uint8List;
      expect(stored.buffer.lengthInBytes, stored.length);
      expect(_decodeValue(hive, stored), payload);
    });

    test('detaches non-lazy addAll entries from shared batch buffer', () async {
      final box = createBox('add_all');
      addTearDown(box.close);
      final handler = IsolatedBoxHandler(box, connection);

      final payload = Uint8List.fromList(List.generate(100, (i) => i & 0xff));
      final addedKeys = await handler.call(
        IsolateMethodCall('box_add_all', 'addAll', {
          'values': _packValues(hive, List.filled(100, payload)),
        }),
      ) as List;

      expect(addedKeys, List.generate(100, (i) => i));
      for (final key in addedKeys) {
        final stored = box.get(key) as Uint8List;
        expect(stored.buffer.lengthInBytes, stored.length);
        expect(_decodeValue(hive, stored), payload);
      }
    });

    test(
        'copies small entry and keeps large dominant entry as view in mixed putAll',
        () async {
      final box = createBox('mixed_batch');
      addTearDown(box.close);
      final handler = IsolatedBoxHandler(box, connection);

      final large = Uint8List.fromList(
        List.generate(70 * 1024, (i) => i & 0xff),
      );
      final small = Uint8List.fromList(List.generate(10, (i) => i));

      await handler.call(
        IsolateMethodCall('box_mixed_batch', 'putAll', {
          'keys': ['large', 'small'],
          'values': _packValues(hive, [large, small]),
        }),
      );

      final storedLarge = box.get('large') as Uint8List;
      final storedSmall = box.get('small') as Uint8List;
      expect(storedSmall.buffer.lengthInBytes, storedSmall.length);
      expect(
        storedLarge.buffer.lengthInBytes - storedLarge.length,
        lessThanOrEqualTo(32),
      );
      expect(_decodeValue(hive, storedLarge), large);
      expect(_decodeValue(hive, storedSmall), small);
    });

    test('lazy box putAll succeeds without retaining value payloads in memory',
        () async {
      final box = createLazyBox('lazy_batch');
      addTearDown(box.close);
      final handler = IsolatedBoxHandler(box, connection);

      final payload = Uint8List.fromList(List.generate(256, (i) => i & 0xff));
      final keys = [for (var i = 0; i < 50; i++) 'k$i'];

      await handler.call(
        IsolateMethodCall('box_lazy_batch', 'putAll', {
          'keys': keys,
          'values': _packValues(hive, List.filled(50, payload)),
        }),
      );

      expect(box.length, 50);
      expect(
        box.keystore.frames.every((frame) => frame.lazy && frame.value == null),
        isTrue,
      );
    });
  });
}
