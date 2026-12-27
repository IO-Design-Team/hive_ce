@TestOn('vm')
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/handler/isolate_entry_point.dart';
import 'package:hive_ce/src/isolate/handler/isolated_box_handler.dart';
import 'package:hive_ce/src/isolate/handler/isolated_hive_handler.dart';
import 'package:hive_ce/src/isolate/isolate_transfer.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/hive_isolate_name.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/impl/isolated_hive_impl_vm.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:isolate_channel/isolate_channel.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../../integration/isolate_test.dart';
import '../common.dart';
import '../mocks.dart';

class _MockIsolateEventSink extends Mock implements IsolateEventSink {}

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

    test(
      'handleHiveMethodCall closes handlers on unregister and delete',
      () async {
        final dir = await getTempDir();
        Hive.init(dir.path);
        addTearDown(Hive.close);

        final connection = IsolateConnection(
          receive: const Stream.empty(),
          close: () {},
        );
        addTearDown(connection.close);

        (IsolatedBoxHandler, bool Function()) createMockHandler(String name) {
          final box = MockBox<Uint8List>();
          var canceled = false;
          final controller = StreamController<BoxEvent>(
            onCancel: () => canceled = true,
          );
          when(() => box.name).thenReturn(name);
          when(() => box.watch(key: any(named: 'key')))
              .thenAnswer((_) => controller.stream);
          final handler = IsolatedBoxHandler(box, connection)
            ..onListen(1, _MockIsolateEventSink());
          return (handler, () => canceled);
        }

        final boxHandlers = <String, IsolatedBoxHandler>{};

        // unregisterBox removes and closes the handler
        final (unregHandler, isUnregCanceled) = createMockHandler('unreg');
        boxHandlers['unreg'] = unregHandler;
        await handleHiveMethodCall(
          IsolateMethodCall('hive', 'unregisterBox', {'name': 'unreg'}),
          connection,
          boxHandlers,
        );
        expect(boxHandlers, isNot(contains('unreg')));
        expect(isUnregCanceled(), isTrue);

        // deleteBoxFromDisk removes and closes the handler
        final (delHandler, isDelCanceled) = createMockHandler('del');
        boxHandlers['del'] = delHandler;
        await handleHiveMethodCall(
          IsolateMethodCall(
            'hive',
            'deleteBoxFromDisk',
            {'name': 'del', 'path': dir.path},
          ),
          connection,
          boxHandlers,
        );
        expect(boxHandlers, isNot(contains('del')));
        expect(isDelCanceled(), isTrue);
      },
    );

    test(
      'isolateEntryPoint removes handler on close and deleteFromDisk',
      () async {
        final dir = await getTempDir();
        final connection = await spawnIsolate(
          isolateEntryPoint,
          debugName: hiveIsolateName,
        );
        addTearDown(connection.close);

        final hiveChannel = IsolateMethodChannel('hive', connection);
        final boxChannel = IsolateMethodChannel('box', connection);

        await hiveChannel.invokeMethod('init', {
          'path': dir.path,
          'logger_level': Logger.level.name,
        });

        final boxName = generateBoxName();
        final openArgs = {
          'name': boxName,
          'lazy': false,
          'crashRecovery': true,
          'path': dir.path,
        };

        await hiveChannel.invokeMethod('openBox', openArgs);
        await boxChannel.invokeMethod('close', {'name': boxName});
        await expectLater(
          () => boxChannel.invokeMethod('length', {'name': boxName}),
          throwsA(
            isA<IsolateException>()
                .having((e) => e.code, 'code', 'no_box_handler'),
          ),
        );

        // Reopening succeeds without an explicit unregisterBox call
        await hiveChannel.invokeMethod('openBox', openArgs);
        expect(await boxChannel.invokeMethod('length', {'name': boxName}), 0);

        await boxChannel.invokeMethod('deleteFromDisk', {'name': boxName});
        await expectLater(
          () => boxChannel.invokeMethod('length', {'name': boxName}),
          throwsA(
            isA<IsolateException>()
                .having((e) => e.code, 'code', 'no_box_handler'),
          ),
        );

        // Reopening succeeds without an explicit unregisterBox call
        await hiveChannel.invokeMethod('openBox', openArgs);
        expect(await boxChannel.invokeMethod('length', {'name': boxName}), 0);
      },
    );
  });

  group('IsolatedHiveImpl VM lifecycle', () {
    test(
      'retries init cleanly after spawnHiveIsolate fails and deduplicates concurrent init',
      () async {
        final hive = IsolatedHiveImpl();
        addTearDown(hive.close);
        final dir = await getTempDir();

        var attempts = 0;
        hive.spawnHiveIsolate = () {
          attempts++;
          if (attempts == 1) {
            return Future.error(StateError('spawn failed'));
          }
          return spawnIsolate(
            createIsolateEntryPoint(),
            debugName: hiveIsolateName,
            onConnect: hive.onConnect,
            onExit: hive.onExit,
          );
        };

        final ins = StubIns();
        await expectLater(
          hive.init(dir.path, isolateNameServer: ins),
          throwsStateError,
        );

        // Concurrent retry calls should share one spawn call
        await Future.wait([
          hive.init(dir.path, isolateNameServer: ins),
          hive.init(dir.path, isolateNameServer: ins),
        ]);
        expect(attempts, 2);

        final box = await hive.openBox(generateBoxName());
        await box.put('a', 1);
        expect(await box.get('a'), 1);
      },
    );
  });
}
