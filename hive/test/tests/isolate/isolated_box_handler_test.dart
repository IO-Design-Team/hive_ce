@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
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

Uint8List _payload(int length, int seed) =>
    Uint8List(length)..fillRange(0, length, seed);

Future<IsolatedBoxHandler> _openHandler() async {
  final hive = HiveImpl()..setIsolated();
  addTearDown(hive.close);

  final box = await hive.openBox<Uint8List>(
    generateBoxName(),
    bytes: Uint8List(0),
  );
  final connection = IsolateConnection(
    receive: const Stream.empty(),
    close: () {},
  );
  addTearDown(connection.close);

  return IsolatedBoxHandler(box, connection);
}

void _expectStored(
  IsolatedBoxHandler handler,
  Object key,
  Uint8List expected, {
  int maxSlack = 0,
}) {
  final stored = expectNotNull((handler.box as Box<Uint8List>).get(key));
  final slack = stored.buffer.lengthInBytes - stored.length;
  expect(
    slack,
    maxSlack == 0 ? 0 : inInclusiveRange(1, maxSlack),
  );
  final decoded = BinaryReaderImpl(stored, TypeRegistryImpl.nullImpl).read();
  expect(decoded, expected);
}

void main() {
  group('IsolatedBoxHandler', () {
    test(
      'putAll detaches small entry and keeps dominant entry as a view',
      () async {
        final handler = await _openHandler();
        final large = _payload(70 * 1024, 1);
        final small = _payload(10, 2);

        await handler(
          IsolateMethodCall(
            'box',
            'putAll',
            {
              'keys': ['large', 'small'],
              'values': _packBatch([large, small]),
            },
          ),
        );

        _expectStored(handler, 'small', small);
        _expectStored(handler, 'large', large, maxSlack: 32);
      },
    );

    test(
      'addAll detaches entries in small batches under 4 KiB',
      () async {
        final handler = await _openHandler();
        final payloads = [for (var i = 0; i < 3; i++) _payload(80, i)];
        final packed = _packBatch(payloads);
        expect((packed as Uint8List).length, lessThan(4096));

        final keys = await handler(
          IsolateMethodCall('box', 'addAll', {'values': packed}),
        ) as List<int>;

        expect(keys, [0, 1, 2]);
        for (var i = 0; i < payloads.length; i++) {
          _expectStored(handler, keys[i], payloads[i]);
        }
      },
    );
  });
}
