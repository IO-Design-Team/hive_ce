@TestOn('vm')
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/handler/isolate_entry_point.dart';
import 'package:hive_ce/src/isolate/handler/isolated_hive_handler.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/hive_isolate.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/hive_isolate_name.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/isolated_hive_impl.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:isolate_channel/isolate_channel.dart';
import 'package:test/test.dart';

import '../util/print_utils.dart';
import '../tests/common.dart';
import 'integration.dart';

/// Exists to silence the warning about not passing an INS
class StubIns extends IsolateNameServer {
  @override
  dynamic lookupPortByName(String name) => null;

  @override
  bool registerPortWithName(dynamic port, String name) => true;

  @override
  bool removePortNameMapping(String name) => true;
}

class TestIns extends IsolateNameServer {
  final _ports = <String, SendPort>{};

  @override
  dynamic lookupPortByName(String name) => _ports[name];

  @override
  bool registerPortWithName(dynamic port, String name) {
    _ports[name] = port;
    return true;
  }

  @override
  bool removePortNameMapping(String name) {
    _ports.remove(name);
    return true;
  }
}

final isolateNameRegex = RegExp(r'\(current isolate: .+?\)');

void main() {
  Future<void> runIsolate({
    required IsolateNameServer ins,
    required String path,
    bool close = false,
  }) {
    return Isolate.run(() async {
      final hive = IsolatedHiveImpl();
      (hive as HiveIsolate).entryPoint =
          (send) => silenceOutput(() => isolateEntryPoint(send));
      await hive.init(path, isolateNameServer: ins);
      final box = await hive.openBox<int>('test');
      for (var i = 0; i < 100; i++) {
        await box.add(i);
      }
      if (close) await hive.close();
    });
  }

  group(
    'isolates',
    () {
      test('single without INS', () async {
        final dir = await getTempDir();
        final hive = IsolatedHiveImpl();
        await hive.init(dir.path, isolateNameServer: StubIns());
        await expectLater(
          runIsolate(ins: StubIns(), path: dir.path, close: true),
          completes,
        );
        final box = await hive.openBox<int>('test');
        expect(await box.length, 100);
      });

      group('multiple', () {
        test('without INS', () async {
          final dir = await getTempDir();
          final hive = IsolatedHiveImpl();
          (hive as HiveIsolate).entryPoint =
              (send) => silenceOutput(() => isolateEntryPoint(send));
          await hive.init(dir.path, isolateNameServer: StubIns());
          await expectLater(
            Future.wait([
              for (var i = 0; i < 100; i++)
                runIsolate(ins: StubIns(), path: dir.path),
            ]),
            completes,
          );
          final box = await hive.openBox<int>('test');
          expect(await box.length, isNot(10000));
        });

        test('with INS', () async {
          final dir = await getTempDir();
          final ins = TestIns();
          final hive = IsolatedHiveImpl();
          await hive.init(dir.path, isolateNameServer: ins);
          await expectLater(
            Future.wait([
              for (var i = 0; i < 100; i++)
                runIsolate(ins: ins, path: dir.path),
            ]),
            completes,
          );
          final box = await hive.openBox<int>('test');
          expect(await box.length, 10000);
        });
      });

      group('warnings', () {
        tearDown(resetLogger);

        test('unsafe isolate', () async {
          final patchedWarning = HiveWarning.unsafeIsolate.message
              .replaceFirst(isolateNameRegex, '');

          final safeOutput = await Isolate.run(
            debugName: 'main',
            () => captureOutput(() => Hive.init(null)).toList(),
          );
          expect(safeOutput, isEmpty);

          final unsafeOutput = await Isolate.run(
            () => captureOutput(() => Hive.init(null)).toList(),
          );
          expect(
            unsafeOutput.first.replaceFirst(isolateNameRegex, ''),
            patchedWarning,
          );

          final ignoredOutput = await Isolate.run(
            () => captureOutput(() {
              HiveLogger.unsafeIsolateWarning = false;
              Hive.init(null);
            }).toList(),
          );
          expect(ignoredOutput, isEmpty);
        });

        test('safe hive isolate', () async {
          final hive = IsolatedHiveImpl();
          addTearDown(hive.close);

          (hive as HiveIsolate).entryPoint = (send) {
            final connection = setupIsolate(send);
            final hiveChannel = IsolateMethodChannel('hive', connection);
            final testChannel = IsolateMethodChannel('test', connection);
            hiveChannel.setMethodCallHandler((_) {});
            testChannel.setMethodCallHandler(
              (_) => captureOutput(() => Hive.init(null)).toList(),
            );
          };
          await hive.init(null, isolateNameServer: StubIns());
          final channel =
              IsolateMethodChannel('test', (hive as HiveIsolate).connection);
          final result = await channel.invokeListMethod('');
          expect(result, isEmpty);
        });

        test('no INS', () async {
          final unsafeOutput =
              await captureOutput(() => IsolatedHiveImpl().init(null)).toList();
          expect(
            unsafeOutput,
            contains(HiveWarning.noIsolateNameServer.message),
          );

          final safeOutput = await captureOutput(
            () => IsolatedHiveImpl().init(null, isolateNameServer: TestIns()),
          ).toList();
          expect(safeOutput, isEmpty);

          final ignoredOutput = await captureOutput(() {
            HiveLogger.noIsolateNameServerWarning = false;
            IsolatedHiveImpl().init(null);
          }).toList();
          expect(ignoredOutput, isEmpty);
        });

        test('unmatched isolation', () async {
          final dir = await getTempDir();
          final path = dir.path;

          await IsolatedHive.init(path, isolateNameServer: StubIns());
          Hive.init(path);

          await IsolatedHive.openBox('box1');
          final output =
              await captureOutput(() => Hive.openBox('box1')).toList();

          expect(
            output,
            contains(HiveWarning.unmatchedIsolation.message),
          );

          await IsolatedHive.openBox('box2');
          final ignoredOutput = await captureOutput(() async {
            HiveLogger.unmatchedIsolationWarning = false;
            await Hive.openBox('box2');
          }).toList();

          expect(
            ignoredOutput,
            isNot(contains(HiveWarning.unmatchedIsolation.message)),
          );
        });

        test('syncs logger config to isolate on init', () async {
          final hive = IsolatedHiveImpl();

          HiveLogger.level = HiveLoggerLevel.error;
          HiveLogger.crcRecomputeWarning = false;
          HiveLogger.bigIntWarning = false;

          (hive as HiveIsolate).entryPoint = (send) {
            final connection = setupIsolate(send);
            final hiveChannel = IsolateMethodChannel('hive', connection);
            final testChannel = IsolateMethodChannel('test', connection);
            hiveChannel.setMethodCallHandler(
              (call) => handleHiveMethodCall(call, connection, {}),
            );
            testChannel.setMethodCallHandler(
              (_) => (
                HiveLogger.level,
                HiveLogger.crcRecomputeWarning,
                HiveLogger.bigIntWarning
              ),
            );
          };

          await hive.init(null, isolateNameServer: StubIns());
          final connection = (hive as HiveIsolate).connection;
          addTearDown(connection.close);

          final channel = IsolateMethodChannel('test', connection);
          final result = await channel.invokeMethod('');
          expect(result, (HiveLoggerLevel.error, false, false));
        });
      });

      test('IsolatedHive data compatible with Hive', () async {
        final dir = await getTempDir();

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final isolatedBox = await isolatedHive.openBox('test');
        await isolatedBox.put('key', 'value');
        await isolatedBox.close();

        final hive = HiveImpl();
        addTearDown(hive.close);
        hive.init(dir.path);

        final box = await hive.openBox('test');
        expect(await box.get('key'), 'value');
      });

      test('Hive data compatible with IsolatedHive', () async {
        final dir = await getTempDir();

        final hive = HiveImpl();
        addTearDown(hive.close);
        hive.init(dir.path);

        final box = await hive.openBox('test');
        await box.put('key', 'value');
        await box.close();

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final isolatedBox = await isolatedHive.openBox('test');
        expect(await isolatedBox.get('key'), 'value');
      });

      test('Encrypted IsolatedHive data compatible with Hive', () async {
        final dir = await getTempDir();
        final cipher = HiveAesCipher(Hive.generateSecureKey());

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final isolatedBox =
            await isolatedHive.openBox('test', encryptionCipher: cipher);
        await isolatedBox.put('key', 'value');
        await isolatedBox.close();

        final hive = HiveImpl();
        addTearDown(hive.close);
        hive.init(dir.path);

        final box = await hive.openBox('test', encryptionCipher: cipher);
        expect(await box.get('key'), 'value');
      });

      test('Encrypted Hive data compatible with IsolatedHive', () async {
        final dir = await getTempDir();
        final cipher = HiveAesCipher(Hive.generateSecureKey());

        final hive = HiveImpl();
        addTearDown(hive.close);
        hive.init(dir.path);

        final box = await hive.openBox('test', encryptionCipher: cipher);
        await box.put('key', 'value');
        await box.close();

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final isolatedBox =
            await isolatedHive.openBox('test', encryptionCipher: cipher);
        expect(await isolatedBox.get('key'), 'value');
      });

      test(
        'IsolatedHive data encrypted with no keyCrc is readable',
        () async {
          final dir = await getTempDir();
          final key = Hive.generateSecureKey();

          final isolatedHive = IsolatedHiveImpl();
          addTearDown(isolatedHive.close);
          await isolatedHive.init(dir.path, isolateNameServer: StubIns());

          final box = await isolatedHive.openBox(
            'test',
            encryptionCipher: ZeroKeyCrcCipher(key),
          );
          await box.put('key', 'value');
          await box.close();

          final box2 = await isolatedHive.openBox(
            'test',
            encryptionCipher: HiveAesCipher(key),
          );
          expect(await box2.get('key'), 'value');
        },
      );

      test('Encrypted IsolatedBox data compatible with IsolatedLazyBox',
          () async {
        final dir = await getTempDir();
        final key = Hive.generateSecureKey();

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final box = await isolatedHive.openBox(
          'test',
          encryptionCipher: HiveAesCipher(key),
        );
        await box.put('key', 'value');
        await box.close();

        final lazyBox = await isolatedHive.openLazyBox(
          'test',
          encryptionCipher: HiveAesCipher(key),
        );
        expect(await lazyBox.get('key'), 'value');
      });

      test('Encrypted IsolatedLazyBox data compatible with IsolatedBox',
          () async {
        final dir = await getTempDir();
        final key = Hive.generateSecureKey();

        final isolatedHive = IsolatedHiveImpl();
        addTearDown(isolatedHive.close);
        await isolatedHive.init(dir.path, isolateNameServer: StubIns());

        final lazyBox = await isolatedHive.openLazyBox(
          'test',
          encryptionCipher: HiveAesCipher(key),
        );
        await lazyBox.put('key', 'value');
        await lazyBox.close();

        final box = await isolatedHive.openBox(
          'test',
          encryptionCipher: HiveAesCipher(key),
        );
        expect(await box.get('key'), 'value');
      });

      test('Stale send port', () async {
        final dir = await getTempDir();
        final hive = IsolatedHiveImpl();
        addTearDown(hive.close);

        final ins = TestIns();
        ins.registerPortWithName(ReceivePort().sendPort, hiveIsolateName);

        var spawned = false;
        (hive as HiveIsolate).spawnHiveIsolate = () {
          spawned = true;
          return spawnIsolate(isolateEntryPoint);
        };

        await hive.init(dir.path, isolateNameServer: ins);

        expect(spawned, isTrue);
      });

      test('large writes', () async {
        final dir = await getTempDir();
        final hive = IsolatedHiveImpl();
        addTearDown(hive.close);
        await hive.init(dir.path, isolateNameServer: StubIns());

        final large = Uint8List.fromList(List.generate(70000, (i) => i & 0xff));
        final ciphers = [null, HiveAesCipher(Hive.generateSecureKey())];
        for (var i = 0; i < ciphers.length; i++) {
          final cipher = ciphers[i];
          final name = 'large_$i';
          final box = await hive.openBox<dynamic>(
            name,
            encryptionCipher: cipher,
          );
          await box.put('a', 'before');
          await box.put('b', 'small');
          await box.put('c', large);
          await box.putAt(0, large);
          final addedKey = await box.add(large);
          await box.putAll({'k1': 'v1', 'k2': large, 'k3': null});
          final addedKeys = await box.addAll(['small', large]);

          await box.close();
          final reopened = await hive.openBox<dynamic>(
            name,
            encryptionCipher: cipher,
          );
          expect(await reopened.get('a'), large);
          expect(await reopened.get('b'), 'small');
          expect(await reopened.get('c'), large);
          expect(await reopened.get(addedKey), large);
          expect(await reopened.get('k1'), 'v1');
          expect(await reopened.get('k2'), large);
          expect(await reopened.get('k3'), isNull);
          expect(await reopened.get(addedKeys[0]), 'small');
          expect(await reopened.get(addedKeys[1]), large);
        }
      });

      test('detached reads', () async {
        final dir = await getTempDir();
        final hive = IsolatedHiveImpl();
        addTearDown(hive.close);
        await hive.init(dir.path, isolateNameServer: StubIns());

        final large = Uint8List.fromList(List.generate(70000, (i) => i & 0xff));
        final box = await hive.openBox<dynamic>('detached');
        final watched1 = box.watch().take(3).toList();
        final watched2 = box.watch(key: 'large1').take(1).toList();
        await box.putAll({'small': 'hi', 'large1': large, 'large2': large});
        expect((await watched1).map((e) => e.value), ['hi', large, large]);
        expect((await watched2).single.value, large);
        await box.close();

        final reopened = await hive.openBox<dynamic>('detached');
        final keys = await reopened.keys;
        final smallIdx = keys.indexOf('small');
        final largeIdx = keys.indexOf('large1');
        final channel =
            IsolateMethodChannel('box', (hive as HiveIsolate).connection);

        final smallWire = await channel.invokeMethod(
          'get',
          {'name': 'detached', 'key': 'small'},
        ) as Uint8List;
        expect(smallWire.buffer.lengthInBytes, lessThanOrEqualTo(4096));

        final largeWire = await channel.invokeMethod(
          'getAt',
          {'name': 'detached', 'index': largeIdx},
        ) as TransferableTypedData;
        expect(largeWire.materialize().asUint8List().length, lessThan(71000));

        expect(await reopened.get('small'), 'hi');
        expect(await reopened.getAt(smallIdx), 'hi');
        expect(await reopened.getAt(largeIdx), large);
      });

      test('packed bulk reads', () async {
        final dir = await getTempDir();
        final hive = IsolatedHiveImpl();
        addTearDown(hive.close);
        await hive.init(dir.path, isolateNameServer: StubIns());

        final cipher = HiveAesCipher(Hive.generateSecureKey());
        final box = await hive.openBox<dynamic>(
          'bulk',
          encryptionCipher: cipher,
        );
        expect(await box.values, isEmpty);
        expect(await box.valuesBetween(), isEmpty);
        expect(await box.toMap(), isEmpty);

        await box.putAll({'a': 'first', 'b': null, 'c': 'last'});
        await box.close();

        final reopened = await hive.openBox<dynamic>(
          'bulk',
          encryptionCipher: cipher,
        );
        expect(await reopened.values, ['first', null, 'last']);
        expect(
          await reopened.valuesBetween(startKey: 'a', endKey: 'b'),
          ['first', null],
        );
        expect(await reopened.valuesBetween(startKey: 'z'), isEmpty);
        expect(
          await reopened.toMap(),
          {'a': 'first', 'b': null, 'c': 'last'},
        );
      });

      test('createIsolateEntryPoint forwards AesCbcPkcs7.nativeCrypt',
          () async {
        final previous = AesCbcPkcs7.nativeCrypt;
        addTearDown(() => AesCbcPkcs7.nativeCrypt = previous);

        installAes256CbcAccelerator(_testAesAccelerator);
        final entry = createIsolateEntryPoint();

        final reply = ReceivePort();
        final isolate = await Isolate.spawn(
          _runEntryCheck,
          (entry, reply.sendPort),
        );
        addTearDown(() {
          reply.close();
          isolate.kill(priority: Isolate.immediate);
        });

        expect(await reply.first, isTrue);
      });
    },
    onPlatform: {
      'chrome': Skip('Isolates are not supported on web'),
    },
  );
}

/// Test cipher that always returns a zero key CRC
class ZeroKeyCrcCipher extends HiveAesCipher {
  ZeroKeyCrcCipher(super.key);

  @override
  int calculateKeyCrc() => 0;
}

const _testAesAccelerator = Aes256CbcAccelerator(
  encrypt: _testAesOp,
  decrypt: _testAesOp,
);

int _testAesOp(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) =>
    0;

void _runEntryCheck((IsolateEntryPoint, SendPort) args) {
  final (entry, out) = args;
  final port = ReceivePort();
  entry(port.sendPort);
  final native = AesCbcPkcs7.nativeCrypt;
  out.send(
    native != null &&
        identical(native.encrypt, _testAesOp) &&
        identical(native.decrypt, _testAesOp),
  );
}
