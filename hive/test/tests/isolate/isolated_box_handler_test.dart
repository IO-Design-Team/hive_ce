@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/box/box_impl.dart';
import 'package:hive_ce/src/box/lazy_box_impl.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/handler/isolated_box_handler.dart';
import 'package:hive_ce/src/isolate/isolate_transfer.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:isolate_channel/isolate_channel.dart';
import 'package:test/test.dart';

import '../common.dart';

Object _packBatch(Iterable<dynamic> values) {
  final writer = BinaryWriterImpl(TypeRegistryImpl.nullImpl);
  for (final value in values) {
    writer.writeLengthPrefixed(value);
  }
  return wrapBytes(writer.toBytes());
}

dynamic _decodeValue(Uint8List bytes) =>
    BinaryReaderImpl(bytes, TypeRegistryImpl.nullImpl).read();

Uint8List _makePayload(int length, int seed) {
  final bytes = Uint8List.fromList(
    List.generate(length, (i) => (seed + i) & 0xff),
  );
  if (length >= 2) {
    bytes[0] = seed & 0xff;
    bytes[1] = (seed >> 8) & 0xff;
  }
  return bytes;
}

Future<(BoxImpl<Uint8List>, IsolatedBoxHandler)> _openBox() async {
  final dir = await getTempDir();
  final hive = HiveImpl()
    ..init(dir.path)
    ..setIsolated();
  addTearDown(hive.close);

  final box =
      await hive.openBox<Uint8List>(generateBoxName()) as BoxImpl<Uint8List>;
  final connection = IsolateConnection(
    receive: const Stream.empty(),
    close: () {},
  );
  addTearDown(connection.close);

  return (box, IsolatedBoxHandler(box, connection));
}

Future<(LazyBoxImpl<Uint8List>, IsolatedBoxHandler)> _openLazyBox() async {
  final dir = await getTempDir();
  final hive = HiveImpl()
    ..init(dir.path)
    ..setIsolated();
  addTearDown(hive.close);

  final box = await hive.openLazyBox<Uint8List>(generateBoxName())
      as LazyBoxImpl<Uint8List>;
  final connection = IsolateConnection(
    receive: const Stream.empty(),
    close: () {},
  );
  addTearDown(connection.close);

  return (box, IsolatedBoxHandler(box, connection));
}

void main() {
  group('IsolatedBoxHandler', () {
    test(
      'non-lazy putAll large batch detaches surviving entry after deletes and compaction',
      () async {
        final (box, handler) = await _openBox();
        final keys = List.generate(1000, (i) => 'k$i');
        final payloads = List.generate(1000, (i) => _makePayload(1000, i));

        await handler(
          IsolateMethodCall(
            'box',
            'putAll',
            {'keys': keys, 'values': _packBatch(payloads)},
          ),
        );
        await handler(
          IsolateMethodCall(
            'box',
            'deleteAll',
            {'keys': keys.sublist(0, 999)},
          ),
        );
        await handler(const IsolateMethodCall('box', 'compact', null));

        expect(box.length, 1);
        final stored = expectNotNull(box.get('k999'));
        expect(stored.buffer.lengthInBytes, stored.length);
        expect(_decodeValue(stored), payloads[999]);
      },
    );

    test(
      'non-lazy putAll small batch under 4 KiB detaches surviving entry after deletes',
      () async {
        final (box, handler) = await _openBox();
        final keys = List.generate(40, (i) => 'k$i');
        final payloads = List.generate(40, (i) => _makePayload(80, i));
        final packed = _packBatch(payloads);
        expect((packed as Uint8List).length, lessThan(4096));

        await handler(
          IsolateMethodCall(
            'box',
            'putAll',
            {'keys': keys, 'values': packed},
          ),
        );
        await handler(
          IsolateMethodCall(
            'box',
            'deleteAll',
            {'keys': keys.sublist(0, 39)},
          ),
        );

        expect(box.length, 1);
        final stored = expectNotNull(box.get('k39'));
        expect(stored.buffer.lengthInBytes, stored.length);
        expect(_decodeValue(stored), payloads[39]);
      },
    );

    test('non-lazy addAll batch detaches stored entries', () async {
      final (box, handler) = await _openBox();
      final payloads = List.generate(50, (i) => _makePayload(200, i));

      final keys = await handler(
        IsolateMethodCall(
          'box',
          'addAll',
          {'values': _packBatch(payloads)},
        ),
      ) as List<int>;

      expect(keys, List.generate(50, (i) => i));
      for (var i = 0; i < payloads.length; i++) {
        final stored = expectNotNull(box.get(keys[i]));
        expect(stored.buffer.lengthInBytes, stored.length);
        expect(_decodeValue(stored), payloads[i]);
      }
    });

    test(
      'mixed non-lazy putAll detaches small entry and keeps dominant entry as view',
      () async {
        final (box, handler) = await _openBox();
        final largePayload = _makePayload(70 * 1024, 1);
        final smallPayload = _makePayload(10, 2);

        await handler(
          IsolateMethodCall(
            'box',
            'putAll',
            {
              'keys': ['large', 'small'],
              'values': _packBatch([largePayload, smallPayload]),
            },
          ),
        );

        final smallStored = expectNotNull(box.get('small'));
        expect(smallStored.buffer.lengthInBytes, smallStored.length);
        expect(_decodeValue(smallStored), smallPayload);

        final largeStored = expectNotNull(box.get('large'));
        expect(
          largeStored.buffer.lengthInBytes,
          greaterThan(largeStored.length),
        );
        expect(
          largeStored.buffer.lengthInBytes - largeStored.length,
          lessThanOrEqualTo(32),
        );
        expect(_decodeValue(largeStored), largePayload);
      },
    );

    test('single-entry non-lazy putAll stays a view', () async {
      final (box, handler) = await _openBox();
      final payload = _makePayload(8 * 1024, 7);

      await handler(
        IsolateMethodCall(
          'box',
          'putAll',
          {
            'keys': ['only'],
            'values': _packBatch([payload]),
          },
        ),
      );

      final stored = expectNotNull(box.get('only'));
      expect(stored.buffer.lengthInBytes, greaterThan(stored.length));
      expect(
        stored.buffer.lengthInBytes - stored.length,
        lessThanOrEqualTo(8),
      );
      expect(_decodeValue(stored), payload);
    });

    test(
      'lazy box putAll succeeds without retaining value payloads in memory',
      () async {
        final (box, handler) = await _openLazyBox();
        final keys = List.generate(100, (i) => 'k$i');
        final payloads = List.generate(100, (i) => _makePayload(1000, i));

        await handler(
          IsolateMethodCall(
            'box',
            'putAll',
            {'keys': keys, 'values': _packBatch(payloads)},
          ),
        );

        expect(box.length, payloads.length);
        expect(
          box.keystore.frames.every((f) => f.lazy && f.value == null),
          isTrue,
        );

        final firstBytes = expectNotNull(await box.get(keys.first));
        final lastBytes = expectNotNull(await box.get(keys.last));
        expect(_decodeValue(firstBytes), payloads.first);
        expect(_decodeValue(lastBytes), payloads.last);
      },
    );
  });
}
