@TestOn('vm')
library;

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

    (BoxImpl<Uint8List>, IsolatedBoxHandler) createHandler(String name) {
      final box = BoxImpl<Uint8List>(
        hive,
        name,
        null,
        (_, __) => false,
        StorageBackendMemory(Uint8List(0), null, null),
        isolated: true,
      );
      addTearDown(box.close);
      return (box, IsolatedBoxHandler(box, connection));
    }

    LazyBoxImpl<Uint8List> createLazyBox(String name) {
      final box = LazyBoxImpl<Uint8List>(
        hive,
        name,
        null,
        (_, __) => false,
        StorageBackendMemory(Uint8List(0), null, null),
        isolated: true,
      );
      addTearDown(box.close);
      return box;
    }

    Future<void> expectPutAllDetached(
      String name, {
      required int count,
      required int payloadLength,
    }) async {
      final (box, handler) = createHandler(name);

      final payload =
          Uint8List.fromList(List.generate(payloadLength, (i) => i & 0xff));
      final keys = [for (var i = 0; i < count; i++) 'k$i'];
      final values = List.filled(count, payload);

      await handler.call(
        IsolateMethodCall('box_$name', 'putAll', {
          'keys': keys,
          'values': _packValues(hive, values),
        }),
      );

      await handler.call(
        IsolateMethodCall('box_$name', 'deleteAll', {
          'keys': keys.sublist(1),
        }),
      );

      final stored = box.get('k0') as Uint8List;
      expect(stored.buffer.lengthInBytes, stored.length);
      expect(_decodeValue(hive, stored), payload);
    }

    test(
      'detaches surviving non-lazy putAll entry from large batch buffer',
      () => expectPutAllDetached(
        'large_batch',
        count: 1000,
        payloadLength: 1000,
      ),
    );

    test(
      'detaches surviving non-lazy putAll entry from small batch buffer',
      () => expectPutAllDetached(
        'small_batch',
        count: 40,
        payloadLength: 80,
      ),
    );

    test('detaches non-lazy addAll entries from shared batch buffer', () async {
      final (box, handler) = createHandler('add_all');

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
      final (box, handler) = createHandler('mixed_batch');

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
