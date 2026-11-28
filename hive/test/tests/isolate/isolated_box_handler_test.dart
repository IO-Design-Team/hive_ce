@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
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

dynamic _decode(Uint8List bytes) =>
    BinaryReaderImpl(bytes, TypeRegistryImpl.nullImpl).read();

Uint8List _payload(int length, [int seed = 0]) => Uint8List(length)
  ..fillRange(0, length, seed & 0xff)
  ..[length - 1] = (seed >> 8) & 0xff;

Future<IsolatedBoxHandler> _openHandler({bool lazy = false}) async {
  final dir = await getTempDir();
  final hive = HiveImpl()
    ..init(dir.path)
    ..setIsolated();
  addTearDown(hive.close);

  final name = generateBoxName();
  final box = lazy
      ? await hive.openLazyBox<Uint8List>(name)
      : await hive.openBox<Uint8List>(name);
  final connection = IsolateConnection(
    receive: const Stream.empty(),
    close: () {},
  );
  addTearDown(connection.close);

  return IsolatedBoxHandler(box, connection);
}

extension on IsolatedBoxHandler {
  Future<dynamic> invoke(String method, [Object? arguments]) =>
      call(IsolateMethodCall('box', method, arguments));

  Future<void> putAll(List<Object> keys, Object values) =>
      invoke('putAll', {'keys': keys, 'values': values});

  void expectStored(Object key, Uint8List expected, {int maxSlack = 0}) {
    final stored = expectNotNull((box as Box<Uint8List>).get(key));
    final slack = stored.buffer.lengthInBytes - stored.length;
    expect(
      slack,
      maxSlack == 0 ? 0 : inInclusiveRange(1, maxSlack),
    );
    expect(_decode(stored), expected);
  }
}

void main() {
  group('IsolatedBoxHandler', () {
    test(
      'non-lazy putAll large batch detaches surviving entry after deletes and compaction',
      () async {
        final handler = await _openHandler();
        final keys = List.generate(1000, (i) => 'k$i');
        final payloads = List.generate(1000, (i) => _payload(1000, i));

        await handler.putAll(keys, _packBatch(payloads));
        await handler.invoke('deleteAll', {'keys': keys.sublist(0, 999)});
        await handler.invoke('compact');

        expect(handler.box.length, 1);
        handler.expectStored('k999', payloads[999]);
      },
    );

    test(
      'non-lazy putAll small batch under 4 KiB detaches surviving entry after deletes',
      () async {
        final handler = await _openHandler();
        final keys = List.generate(40, (i) => 'k$i');
        final payloads = List.generate(40, (i) => _payload(80, i));
        final packed = _packBatch(payloads);
        expect((packed as Uint8List).length, lessThan(4096));

        await handler.putAll(keys, packed);
        await handler.invoke('deleteAll', {'keys': keys.sublist(0, 39)});

        expect(handler.box.length, 1);
        handler.expectStored('k39', payloads[39]);
      },
    );

    test('non-lazy addAll batch detaches stored entries', () async {
      final handler = await _openHandler();
      final payloads = List.generate(50, (i) => _payload(200, i));

      final keys = await handler.invoke(
        'addAll',
        {'values': _packBatch(payloads)},
      ) as List<int>;

      expect(keys, List.generate(50, (i) => i));
      for (var i = 0; i < payloads.length; i++) {
        handler.expectStored(keys[i], payloads[i]);
      }
    });

    test(
      'mixed non-lazy putAll detaches small entry and keeps dominant entry as view',
      () async {
        final handler = await _openHandler();
        final large = _payload(70 * 1024, 1);
        final small = _payload(10, 2);

        await handler.putAll(
          ['large', 'small'],
          _packBatch([large, small]),
        );

        handler.expectStored('small', small);
        handler.expectStored('large', large, maxSlack: 32);
      },
    );

    test('single-entry non-lazy putAll stays a view', () async {
      final handler = await _openHandler();
      final payload = _payload(8 * 1024, 7);

      await handler.putAll(['only'], _packBatch([payload]));

      handler.expectStored('only', payload, maxSlack: 8);
    });

    test(
      'lazy box putAll succeeds without retaining value payloads in memory',
      () async {
        final handler = await _openHandler(lazy: true);
        final box = handler.box as LazyBoxImpl<Uint8List>;
        final keys = List.generate(100, (i) => 'k$i');
        final payloads = List.generate(100, (i) => _payload(1000, i));

        await handler.putAll(keys, _packBatch(payloads));

        expect(box.length, payloads.length);
        expect(
          box.keystore.frames.every((f) => f.lazy && f.value == null),
          isTrue,
        );
        expect(
          _decode(expectNotNull(await box.get(keys.first))),
          payloads.first,
        );
        expect(_decode(expectNotNull(await box.get(keys.last))), payloads.last);
      },
    );
  });
}
