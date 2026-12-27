@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/vm/read_write_sync.dart';
import 'package:hive_ce/src/backend/vm/storage_backend_vm.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/keystore.dart';
import 'package:hive_ce/src/io/file_io.dart';
import 'package:hive_ce/src/io/frame_io_helper.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../../common.dart';
import '../../frames.dart';
import '../../mocks.dart';

const testMap = {
  'SomeKey': 123,
  'AnotherKey': ['Just', 456, 'a', 333, 'List'],
  'Random Double list': [1.0, 2.0, 10.0, double.infinity],
  'Unicode:': '👋',
  'Null': null,
  'LastKey': true,
};

Uint8List getFrameBytes(Iterable<Frame> frames) {
  final writer = BinaryWriterImpl(testRegistry);
  for (final frame in frames) {
    writer.writeFrame(frame);
  }
  return writer.toBytes();
}

StorageBackendVm _getBackend({
  File? file,
  File? lockFile,
  bool crashRecovery = false,
  HiveCipher? cipher,
  int? keyCrc,
  FrameIoHelper? ioHelper,
  ReadWriteSync? sync,
  RandomAccessFile? readRaf,
  RandomAccessFile? writeRaf,
}) {
  final backend = StorageBackendVm.debug(
    file ?? MockFile(),
    lockFile ?? MockFile(),
    crashRecovery,
    cipher,
    keyCrc,
    ioHelper ?? MockFrameIoHelper(),
    sync ?? ReadWriteSync(),
  );
  if (readRaf != null) {
    backend.readRaf = readRaf;
  }
  if (writeRaf != null) {
    backend.writeRaf = writeRaf;
  }
  return backend;
}

void main() {
  setUpAll(() {
    registerFallbackValue(KeystoreFake());
    registerFallbackValue(TypeRegistryFake());
  });

  group('StorageBackendVm', () {
    test('.path returns path for of open box file', () {
      // This is a test
      // ignore: rexios_lints/do_not_use_raw_paths
      final file = File('some/path');
      final backend = _getBackend(file: file);
      expect(backend.path, 'some/path');
    });

    test('.supportsCompaction is true', () {
      final backend = _getBackend();
      expect(backend.supportsCompaction, true);
    });

    group('.open()', () {
      test('readFile & writeFile', () async {
        final file = MockFile();
        final readRaf = MockRandomAccessFile();
        final writeRaf = MockRandomAccessFile();
        when(file.open).thenAnswer((i) => Future.value(readRaf));
        when(() => file.open(mode: FileMode.writeOnlyAppend))
            .thenAnswer((i) => Future.value(writeRaf));
        when(writeRaf.length).thenAnswer((_) => Future.value(0));

        final backend = _getBackend(file: file);
        await backend.open();
        expect(backend.readRaf, readRaf);
        expect(backend.writeRaf, writeRaf);
      });

      test('writeOffset', () async {
        final file = MockFile();
        final writeFile = MockRandomAccessFile();
        final readRaf = MockRandomAccessFile();
        when(() => file.open(mode: FileMode.writeOnlyAppend))
            .thenAnswer((i) => Future.value(writeFile));
        when(file.open).thenAnswer((i) => Future.value(readRaf));
        when(writeFile.length).thenAnswer((i) => Future.value(123));

        final backend = _getBackend(file: file);
        await backend.open();
        expect(backend.writeOffset, 123);
      });
    });

    group('.initialize()', () {
      File getLockFile() {
        final lockMockFile = MockFile();
        when(() => lockMockFile.open(mode: FileMode.write))
            .thenAnswer((i) => Future.value(MockRandomAccessFile()));
        return lockMockFile;
      }

      FrameIoHelper getFrameIoHelper(int recoveryOffset) {
        final helper = MockFrameIoHelper();
        when(
          () => helper.framesFromFile(
            any(),
            any(),
            any(),
            any(),
            any(),
          ),
        ).thenAnswer((i) => Future.value(recoveryOffset));
        when(
          () => helper.keysFromFile(
            any(),
            any(),
            any(),
            any(),
          ),
        ).thenAnswer((i) => Future.value(recoveryOffset));
        return helper;
      }

      void runTests(bool lazy) {
        test('opens lock file and acquires lock', () async {
          final lockFile = MockFile();
          final lockRaf = MockRandomAccessFile();
          when(() => lockFile.open(mode: FileMode.write))
              .thenAnswer((i) => Future.value(lockRaf));
          when(lockRaf.lock).thenAnswer((i) => Future.value(lockRaf));

          final backend = _getBackend(
            lockFile: lockFile,
            ioHelper: getFrameIoHelper(-1),
          );
          when(() => backend.path).thenReturn('nullPath');

          await backend.initialize(
            TypeRegistryImpl.nullImpl,
            MockKeystore(),
            lazy,
          );
          verify(lockRaf.lock);
        });

        test('recoveryOffset with crash recovery', () async {
          final writeRaf = MockRandomAccessFile();
          final lockFile = getLockFile();
          final lockRaf = MockRandomAccessFile();

          final backend = _getBackend(
            lockFile: lockFile,
            ioHelper: getFrameIoHelper(20),
            crashRecovery: true,
            writeRaf: writeRaf,
          );
          when(() => backend.path).thenReturn('nullPath');
          when(() => lockFile.open(mode: FileMode.write))
              .thenAnswer((i) => Future.value(lockRaf));
          when(lockRaf.lock).thenAnswer((i) => Future.value(lockRaf));
          when(() => writeRaf.truncate(20))
              .thenAnswer((i) => Future.value(writeRaf));
          when(() => writeRaf.setPosition(20))
              .thenAnswer((i) => Future.value(writeRaf));

          await backend.initialize(
            TypeRegistryImpl.nullImpl,
            MockKeystore(),
            lazy,
          );
          verify(() => writeRaf.truncate(20));
          verify(() => writeRaf.setPosition(20));
        });

        test('recoveryOffset without crash recovery', () async {
          final lockFile = getLockFile();
          final lockRaf = MockRandomAccessFile();

          final backend = _getBackend(
            lockFile: lockFile,
            ioHelper: getFrameIoHelper(20),
            crashRecovery: false,
          );
          when(() => backend.path).thenReturn('nullPath');
          when(() => lockFile.open(mode: FileMode.write))
              .thenAnswer((i) => Future.value(lockRaf));
          when(lockRaf.lock).thenAnswer((i) => Future.value(lockRaf));

          await expectLater(
            () => backend.initialize(
              TypeRegistryImpl.nullImpl,
              MockKeystore(),
              lazy,
            ),
            throwsHiveError(['corrupted']),
          );
        });
      }

      group('(not lazy)', () {
        runTests(false);
      });

      group('(lazy)', () {
        runTests(true);
      });
    });

    group('.readValue()', () {
      test('reads value with offset', () async {
        final frameBytes = getFrameBytes([Frame('test', 123)]);
        final readRaf = await getTempRaf([1, 2, 3, 4, 5, ...frameBytes]);

        final backend = _getBackend(readRaf: readRaf)
          // The registry needs to be initialized before reading values, and
          // because we do not call StorageBackendVM.initialize(), we set it
          // manually.
          ..registry = TypeRegistryImpl.nullImpl;
        final value = await backend.readValue(
          Frame('test', 123, length: frameBytes.length, offset: 5),
        );
        expect(value, 123);

        await readRaf.close();
      });

      test('throws exception when frame cannot be read', () async {
        final readRaf = await getTempRaf([1, 2, 3, 4, 5]);
        final backend = _getBackend(readRaf: readRaf)
          // The registry needs to be initialized before reading values, and
          // because we do not call StorageBackendVM.initialize(), we set it
          // manually.
          ..registry = TypeRegistryImpl.nullImpl;

        final frame = Frame('test', 123, length: frameBytes.length, offset: 0);
        await expectLater(
          () => backend.readValue(frame),
          throwsHiveError(['corrupted']),
        );

        await readRaf.close();
      });

      test('skips sequential seeks but seeks again after a read error',
          () async {
        final first = getFrameBytes([Frame('k1', 123)]);
        final second = getFrameBytes([Frame('k2', 456)]);
        final readRaf = MockRandomAccessFile();
        when(() => readRaf.setPosition(any())).thenAnswer((_) async => readRaf);
        var reads = 0;
        when(() => readRaf.read(any())).thenAnswer((_) async {
          if (++reads == 1) return first;
          if (reads == 2) throw const FileSystemException('read failed');
          return second;
        });

        final backend = _getBackend(readRaf: readRaf)
          ..registry = TypeRegistryImpl.nullImpl;
        final f1 = Frame.lazy('k1', length: first.length, offset: 0);
        final f2 =
            Frame.lazy('k2', length: second.length, offset: first.length);

        expect(await backend.readValue(f1), 123);
        await expectLater(
          backend.readValue(f2),
          throwsA(isA<FileSystemException>()),
        );
        verify(() => readRaf.setPosition(0)).called(1);
        verifyNever(() => readRaf.setPosition(first.length));

        expect(await backend.readValue(f2), 456);
        verify(() => readRaf.setPosition(first.length)).called(1);
      });
    });

    group('.writeFrames()', () {
      test('writes bytes', () async {
        final frames = [Frame('key1', 'value'), Frame('key2', null)];
        final bytes = getFrameBytes(frames);

        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.setPosition(0))
            .thenAnswer((i) => Future.value(writeRaf));
        when(() => writeRaf.writeFrom(bytes))
            .thenAnswer((i) => Future.value(writeRaf));

        final backend = _getBackend(writeRaf: writeRaf)
          // The registry needs to be initialized before writing values, and
          // because we do not call StorageBackendVM.initialize(), we set it
          // manually.
          ..registry = TypeRegistryImpl.nullImpl;

        await backend.writeFrames(frames);
        verify(() => writeRaf.writeFrom(bytes));
      });

      test('updates offsets', () async {
        final frames = [Frame('key1', 'value'), Frame('key2', null)];

        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.setPosition(5))
            .thenAnswer((i) => Future.value(writeRaf));
        when(() => writeRaf.writeFrom(any()))
            .thenAnswer((i) => Future.value(writeRaf));

        final backend = _getBackend(writeRaf: writeRaf)
          // The registry needs to be initialized before writing values, and
          // because we do not call StorageBackendVM.initialize(), we set it
          // manually.
          ..registry = TypeRegistryImpl.nullImpl;
        backend.writeOffset = 5;

        await backend.writeFrames(frames);
        expect(frames, [
          Frame('key1', 'value', length: 24, offset: 5),
          Frame('key2', null, length: 15, offset: 29),
        ]);
        expect(backend.writeOffset, 44);
      });

      test('resets writeOffset on error', () async {
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenThrow('error');
        final backend = _getBackend(writeRaf: writeRaf)
          // The registry needs to be initialized before writing values, and
          // because we do not call StorageBackendVM.initialize(), we set it
          // manually.
          ..registry = TypeRegistryImpl.nullImpl;
        backend.writeOffset = 123;

        await expectLater(
          () => backend.writeFrames([Frame('key1', 'value')]),
          throwsA(anything),
        );
        verify(() => writeRaf.setPosition(123));
        expect(backend.writeOffset, 123);
      });

      test('reuses the writer buffer after a serialization error', () async {
        final buffers = <ByteBuffer>[];
        final written = <Uint8List>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenAnswer((i) async {
          final bytes = i.positionalArguments.first as Uint8List;
          buffers.add(bytes.buffer);
          written.add(Uint8List.fromList(bytes));
          return writeRaf;
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();
        final first = [Frame('k1', 'first')];
        final second = [Frame('k2', 'second')];
        await backend.writeFrames(first);
        await expectLater(
          backend.writeFrames([Frame('bad', Object())]),
          throwsA(isA<HiveError>()),
        );
        await backend.writeFrames(second);

        expect(written, [getFrameBytes(first), getFrameBytes(second)]);
        expect(buffers.last, buffers.first);
      });

      test('coalesces concurrent writes into a single writeFrom call',
          () async {
        final firstGate = Completer<void>();
        final written = <Uint8List>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenAnswer((i) async {
          final bytes = Uint8List.fromList(
            i.positionalArguments.first as Uint8List,
          );
          written.add(bytes);
          if (written.length == 1) await firstGate.future;
          return writeRaf;
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final f2 = Frame('k2', 'two');
        final f3 = Frame('k3', 'three');

        final p1 = backend.writeFrames([f1]);
        final p2 = backend.writeFrames([f2]);
        final p3 = backend.writeFrames([f3]);

        firstGate.complete();
        await Future.wait([p1, p2, p3]);

        final len1 = getFrameBytes([f1]).length;
        final len2 = getFrameBytes([f2]).length;
        final len3 = getFrameBytes([f3]).length;
        expect(written, [
          getFrameBytes([f1]),
          getFrameBytes([f2, f3]),
        ]);
        expect(f1.offset, 0);
        expect(f2.offset, len1);
        expect(f3.offset, len1 + len2);
        expect(backend.writeOffset, len1 + len2 + len3);
      });

      test('isolates serialization errors inside a coalesced batch', () async {
        final firstGate = Completer<void>();
        final written = <Uint8List>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenAnswer((i) async {
          written.add(
            Uint8List.fromList(i.positionalArguments.first as Uint8List),
          );
          if (written.length == 1) await firstGate.future;
          return writeRaf;
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final fGood = Frame('k2', 'good');

        final p1 = backend.writeFrames([f1]);
        final pBad = backend.writeFrames([Frame('bad', Object())]);
        final pGood = backend.writeFrames([fGood]);

        firstGate.complete();
        await p1;
        await expectLater(pBad, throwsA(isA<HiveError>()));
        await pGood;

        expect(written, [
          getFrameBytes([f1]),
          getFrameBytes([fGood]),
        ]);
        expect(fGood.offset, f1.length);
      });

      test('fails all entries in a coalesced batch on disk write error',
          () async {
        final firstGate = Completer<void>();
        var calls = 0;
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.setPosition(any()))
            .thenAnswer((_) => Future.value(writeRaf));
        when(() => writeRaf.writeFrom(any())).thenAnswer((_) async {
          calls++;
          if (calls == 1) {
            await firstGate.future;
            return writeRaf;
          }
          throw const FileSystemException('disk full');
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final p1 = backend.writeFrames([f1]);
        final p2 = backend.writeFrames([Frame('k2', 'two')]);
        final p3 = backend.writeFrames([Frame('k3', 'three')]);

        firstGate.complete();
        await p1;
        await expectLater(p2, throwsA(isA<FileSystemException>()));
        await expectLater(p3, throwsA(isA<FileSystemException>()));

        final len1 = getFrameBytes([f1]).length;
        verify(() => writeRaf.setPosition(len1)).called(1);
        expect(backend.writeOffset, len1);
      });

      test('seals pending batch at flush barrier', () async {
        final firstGate = Completer<void>();
        final events = <String>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenAnswer((i) async {
          events.add(
            'write:${(i.positionalArguments.first as Uint8List).length}',
          );
          if (events.length == 1) await firstGate.future;
          return writeRaf;
        });
        when(writeRaf.flush).thenAnswer((_) async {
          events.add('flush');
          return writeRaf;
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final f2 = Frame('k2', 'two');
        final f3 = Frame('k3', 'three');

        final p1 = backend.writeFrames([f1]);
        final p2 = backend.writeFrames([f2]);
        final pFlush = backend.flush();
        final p3 = backend.writeFrames([f3]);

        firstGate.complete();
        await Future.wait([p1, p2, pFlush, p3]);

        expect(events, [
          'write:${getFrameBytes([f1]).length}',
          'write:${getFrameBytes([f2]).length}',
          'flush',
          'write:${getFrameBytes([f3]).length}',
        ]);
      });

      test('coalesces concurrent isolated writes into a single writeFromSync',
          () async {
        final written = <Uint8List>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFromSync(any())).thenAnswer((i) {
          written.add(
            Uint8List.fromList(i.positionalArguments.first as Uint8List),
          );
        });

        final backend = StorageBackendVm(
          MockFile(),
          MockFile(),
          false,
          null,
          null,
          isolated: true,
        )
          ..writeRaf = writeRaf
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final f2 = Frame('k2', 'two');
        final f3 = Frame('k3', 'three');

        await Future.wait([
          backend.writeFrames([f1]),
          backend.writeFrames([f2]),
          backend.writeFrames([f3]),
        ]);

        final len1 = getFrameBytes([f1]).length;
        final len2 = getFrameBytes([f2]).length;
        final len3 = getFrameBytes([f3]).length;
        expect(written, [
          getFrameBytes([f1]),
          getFrameBytes([f2, f3]),
        ]);
        expect(f1.offset, 0);
        expect(f2.offset, len1);
        expect(f3.offset, len1 + len2);
        expect(backend.writeOffset, len1 + len2 + len3);
      });

      test('skips disk write when all entries in a coalesced batch fail',
          () async {
        final firstGate = Completer<void>();
        final written = <Uint8List>[];
        final writeRaf = MockRandomAccessFile();
        when(() => writeRaf.writeFrom(any())).thenAnswer((i) async {
          written.add(
            Uint8List.fromList(i.positionalArguments.first as Uint8List),
          );
          if (written.length == 1) await firstGate.future;
          return writeRaf;
        });

        final backend = _getBackend(writeRaf: writeRaf)
          ..registry = TypeRegistryImpl();

        final f1 = Frame('k1', 'one');
        final p1 = backend.writeFrames([f1]);
        final pBad1 = backend.writeFrames([Frame('bad1', Object())]);
        final pBad2 = backend.writeFrames([Frame('bad2', Object())]);

        firstGate.complete();
        await p1;
        await expectLater(pBad1, throwsA(isA<HiveError>()));
        await expectLater(pBad2, throwsA(isA<HiveError>()));

        final fAfter = Frame('k2', 'after');
        await backend.writeFrames([fAfter]);

        expect(written, [
          getFrameBytes([f1]),
          getFrameBytes([fAfter]),
        ]);
        expect(fAfter.offset, f1.length);
      });
    });

    /*group('.compact()', () {
      //TODO improve this test
      test('check compaction', () async {
        var bytes = BytesBuilder();
        var comparisonBytes = BytesBuilder();
        var entries = <String, Frame>{};

        void addFrame(String key, dynamic val, [bool keep = false]) {
          var frameBytes = Frame(key, val).toBytes(null, null);
          if (keep) {
            entries[key] = Frame(key, val,
                length: frameBytes.length, offset: bytes.length);
            comparisonBytes.add(frameBytes);
          } else {
            entries.remove(key);
          }
          bytes.add(frameBytes);
        }

        for (var i = 0; i < 1000; i++) {
          for (var key in testMap.keys) {
            addFrame(key, testMap[key]);
            addFrame(key, null);
          }
        }

        for (var key in testMap.keys) {
          addFrame(key, 12345);
          addFrame(key, null);
          addFrame(key, 'This is a test');
          addFrame(key, testMap[key], true);
        }

        var boxFile = await getTempFile();
        await boxFile.writeAsBytes(bytes.toBytes());

        var syncedFile = SyncedFile(boxFile.path);
        await syncedFile.open();
        var backend = StorageBackendVm(syncedFile, null);

        await backend.compact(entries.values);

        var compactedBytes = await File(backend.path).readAsBytes();
        expect(compactedBytes, comparisonBytes.toBytes());

        await backend.close();
      });

      test('throws error if corrupted', () async {
        var bytes = BytesBuilder();
        var boxFile = await getTempFile(); 
        var syncedFile = SyncedFile(boxFile.path);
        await syncedFile.open();

        var box = BoxImplVm(
            HiveImpl(), path.basename(boxFile.path), BoxOptions(), syncedFile);
        await box.put('test', true);
        await box.put('test2', 'hello');
        await box.put('test', 'world');

        await syncedFile.truncate(await boxFile.length() - 1);

        expect(() => box.compact(), throwsHiveError(['unexpected eof']));
      });
    });*/

    test('.compact() flushes the new file to disk before the rename', () async {
      final file = MockFile();
      final readRaf = MockRandomAccessFile();
      final writeRaf = MockRandomAccessFile();
      final compactFile = MockFile();
      final compactRaf = MockRandomAccessFile();

      when(() => file.path).thenReturn('box.hive');
      when(file.open).thenAnswer((i) => Future.value(readRaf));
      when(() => file.open(mode: FileMode.writeOnlyAppend))
          .thenAnswer((i) => Future.value(writeRaf));
      when(writeRaf.length).thenAnswer((i) => Future.value(4));
      when(() => readRaf.setPosition(0))
          .thenAnswer((i) => Future.value(readRaf));
      when(() => readRaf.readInto(any(), any(), any()))
          .thenAnswer((i) => Future.value(4));
      returnFutureVoid(when(readRaf.close));
      returnFutureVoid(when(writeRaf.close));

      when(() => compactFile.open(mode: FileMode.write))
          .thenAnswer((i) => Future.value(compactRaf));
      when(() => compactRaf.writeFrom(any()))
          .thenAnswer((i) => Future.value(compactRaf));
      when(compactRaf.flush).thenAnswer((i) => Future.value(compactRaf));
      returnFutureVoid(when(compactRaf.close));
      when(() => compactFile.rename('box.hive'))
          .thenAnswer((i) => Future.value(file));

      final backend = _getBackend(
        file: file,
        readRaf: readRaf,
        writeRaf: writeRaf,
      );

      await IOOverrides.runZoned(
        () => backend.compact([Frame('key', 'value', length: 4, offset: 0)]),
        createFile: (path) {
          expect(path, 'box.hivec');
          return compactFile;
        },
      );
      verifyInOrder([
        () => compactRaf.writeFrom(any()),
        compactRaf.flush,
        compactRaf.close,
        () => compactFile.rename('box.hive'),
      ]);
    });

    test('.clear()', () async {
      final writeRaf = MockRandomAccessFile();
      when(() => writeRaf.truncate(0))
          .thenAnswer((i) => Future.value(writeRaf));
      when(() => writeRaf.setPosition(0))
          .thenAnswer((i) => Future.value(writeRaf));
      final backend = _getBackend(writeRaf: writeRaf);
      backend.writeOffset = 111;

      await backend.clear();
      verify(() => writeRaf.truncate(0));
      verify(() => writeRaf.setPosition(0));
      expect(backend.writeOffset, 0);
    });

    test('.close()', () async {
      final readRaf = MockRandomAccessFile();
      final writeRaf = MockRandomAccessFile();
      final lockRaf = MockRandomAccessFile();
      final lockFile = MockFile();

      returnFutureVoid(when(readRaf.close));
      returnFutureVoid(when(writeRaf.close));
      returnFutureVoid(when(lockRaf.close));
      when(lockFile.delete).thenAnswer((i) => Future.value(lockFile));

      final backend = _getBackend(
        lockFile: lockFile,
        readRaf: readRaf,
        writeRaf: writeRaf,
      );
      backend.lockRaf = lockRaf;

      await backend.close();
      verifyInOrder([
        readRaf.close,
        writeRaf.close,
        lockRaf.close,
        lockFile.delete,
      ]);
    });

    test('.deleteFromDisk()', () async {
      final readRaf = MockRandomAccessFile();
      final writeRaf = MockRandomAccessFile();
      final lockRaf = MockRandomAccessFile();
      final lockFile = MockFile();
      final file = MockFile();

      returnFutureVoid(when(readRaf.close));
      returnFutureVoid(when(writeRaf.close));
      returnFutureVoid(when(lockRaf.close));
      when(lockFile.delete).thenAnswer((i) => Future.value(lockFile));
      when(file.delete).thenAnswer((i) => Future.value(file));

      final backend = _getBackend(
        file: file,
        lockFile: lockFile,
        readRaf: readRaf,
        writeRaf: writeRaf,
      );
      backend.lockRaf = lockRaf;

      await backend.deleteFromDisk();
      verifyInOrder([
        readRaf.close,
        writeRaf.close,
        lockRaf.close,
        lockFile.delete,
        file.delete,
      ]);
    });

    test('isolated sync lifecycle (open, initialize, compact, clear, delete)',
        () async {
      addTearDown(() => fileIo = FileIo.async);
      fileIo = FileIo.sync;
      final dir = await getTempDir();
      final file = File(path.join(dir.path, 'iso.hive'))..createSync();
      final lockFile = File(path.join(dir.path, 'iso.lock'));

      Future<(StorageBackendVm, Keystore)> open({bool lazy = false}) async {
        final backend = StorageBackendVm(file, lockFile, true, null, null);
        await backend.open();
        final keystore = Keystore.debug();
        await backend.initialize(
          TypeRegistryImpl.nullImpl,
          keystore,
          lazy,
          isolated: true,
        );
        return (backend, keystore);
      }

      final (backend, store) = await open();
      final live = Frame('k2', 'v2');
      final frames = [Frame('k1', 'v1'), live, Frame.deleted('k1')];
      await backend.writeFrames(frames);
      for (final frame in frames) {
        store.insert(frame);
      }
      await backend.flush();
      await backend.compact(store.frames);
      expect(await backend.readValue(live), 'v2');
      await backend.close();

      final (lazyBackend, lazyStore) = await open(lazy: true);
      expect(lazyStore.getKeys(), ['k2']);
      await lazyBackend.close();

      final (reopened, reopenedStore) = await open();
      final k2 = reopenedStore.get('k2') ?? fail('Missing k2 after reopen');
      expect(await reopened.readValue(k2), 'v2');
      await reopened.clear();
      expect(reopened.writeOffset, 0);
      await reopened.deleteFromDisk();
      expect(file.existsSync(), isFalse);
    });
  });
}
