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
  bool? isWindows,
}) {
  final backend = StorageBackendVm.debug(
    file ?? MockFile(),
    lockFile ?? MockFile(),
    crashRecovery,
    cipher,
    keyCrc,
    ioHelper ?? MockFrameIoHelper(),
    sync ?? ReadWriteSync(),
    isWindows: isWindows,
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
        when(() => writeRaf.truncate(123))
            .thenAnswer((i) => Future.value(writeRaf));
        when(() => writeRaf.setPosition(123))
            .thenAnswer((i) => Future.value(writeRaf));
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
        verify(() => writeRaf.truncate(123));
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

      test('coalesces writes and reports serialization errors in order',
          () async {
        final file = MockRandomAccessFile();
        when(() => file.writeFrom(any())).thenAnswer((_) async => file);
        final backend = _getBackend(writeRaf: file)
          ..registry = TypeRegistryImpl();
        final first = Frame('k1', 'one');
        final last = Frame('k3', 'three');
        final completed = <String>[];

        await Future.wait([
          backend
              .writeFrames([first]).whenComplete(() => completed.add('first')),
          expectLater(
            backend.writeFrames([Frame('bad', Object())]).whenComplete(
              () => completed.add('bad'),
            ),
            throwsA(isA<HiveError>()),
          ),
          backend.writeFrames([last]).whenComplete(() => completed.add('last')),
        ]);

        expect(completed, ['first', 'bad', 'last']);
        final bytes = getFrameBytes([first, last]);
        verify(() => file.writeFrom(bytes)).called(1);
        verifyNoMoreInteractions(file);
        expect(first.offset, 0);
        expect(last.offset, first.length);
        expect(backend.writeOffset, bytes.length);
      });

      test('a disk error fails only the remaining writes', () async {
        final file = MockRandomAccessFile();
        when(() => file.truncate(any())).thenAnswer((_) async => file);
        when(() => file.setPosition(any())).thenAnswer((_) async => file);
        var calls = 0;
        when(() => file.writeFrom(any())).thenAnswer((_) async {
          if (calls++ == 0) return file;
          throw const FileSystemException('disk full');
        });

        final backend = _getBackend(writeRaf: file)
          ..registry = TypeRegistryImpl();
        final first = Frame('k1', Uint8List(64 * 1024));
        final second = Frame('k2', Uint8List(64 * 1024));
        final diskError = throwsA(isA<FileSystemException>());
        await Future.wait([
          backend.writeFrames([first]),
          expectLater(backend.writeFrames([second]), diskError),
          expectLater(backend.writeFrames([Frame('k3', 'three')]), diskError),
        ]);

        expect(calls, 2);
        expect(backend.writeOffset, first.length);
        verify(() => file.truncate(backend.writeOffset)).called(1);
        verify(() => file.setPosition(backend.writeOffset)).called(1);
      });

      test('keeps flush between queued writes', () async {
        final file = MockRandomAccessFile();
        when(() => file.writeFrom(any())).thenAnswer((_) async => file);
        when(file.flush).thenAnswer((_) async => file);
        final backend = _getBackend(writeRaf: file)
          ..registry = TypeRegistryImpl();

        await Future.wait([
          backend.writeFrames([Frame('k1', 'one')]),
          backend.flush(),
          backend.writeFrames([Frame('k2', 'two')]),
        ]);

        verifyInOrder([
          () => file.writeFrom(any()),
          file.flush,
          () => file.writeFrom(any()),
        ]);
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

    test(
        '.compact() shares in-flight compaction future with concurrent callers',
        () async {
      final file = MockFile();
      final readRaf = MockRandomAccessFile();
      final writeRaf = MockRandomAccessFile();
      final compactFile = MockFile();
      final compactRaf = MockRandomAccessFile();
      final flushCompleter = Completer<RandomAccessFile>();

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
      when(compactRaf.flush).thenAnswer((i) => flushCompleter.future);
      returnFutureVoid(when(compactRaf.close));
      when(() => compactFile.rename('box.hive'))
          .thenAnswer((i) => Future.value(file));

      final backend = _getBackend(
        file: file,
        readRaf: readRaf,
        writeRaf: writeRaf,
      );

      await IOOverrides.runZoned(
        () async {
          final frame = Frame('key', 'value', length: 4, offset: 0);
          var secondDone = false;
          final first = backend.compact([frame]);
          final second = backend.compact([frame]);
          expect(second, same(first));
          unawaited(second.whenComplete(() => secondDone = true));

          await pumpEventQueue();
          expect(secondDone, isFalse);

          flushCompleter.complete(compactRaf);
          await Future.wait([first, second]);
          expect(secondDone, isTrue);
        },
        createFile: (_) => compactFile,
      );
      verify(() => compactFile.open(mode: FileMode.write)).called(1);
    });

    test('.compact() deletes temp file if writing fails', () async {
      final file = MockFile();
      final readRaf = MockRandomAccessFile();
      final writeRaf = MockRandomAccessFile();
      final compactFile = MockFile();
      final compactRaf = MockRandomAccessFile();

      when(() => file.path).thenReturn('box.hive');
      when(() => readRaf.setPosition(0))
          .thenAnswer((i) => Future.value(readRaf));
      when(() => readRaf.readInto(any(), any(), any()))
          .thenAnswer((i) => Future.value(4));
      when(() => compactFile.open(mode: FileMode.write))
          .thenAnswer((i) => Future.value(compactRaf));
      when(() => compactRaf.writeFrom(any()))
          .thenThrow(const FileSystemException('disk full'));
      returnFutureVoid(when(compactRaf.close));
      when(compactFile.exists).thenAnswer((i) => Future.value(true));
      when(compactFile.delete).thenAnswer((i) => Future.value(compactFile));

      final backend = _getBackend(
        file: file,
        readRaf: readRaf,
        writeRaf: writeRaf,
      );

      await IOOverrides.runZoned(
        () => expectLater(
          () => backend.compact([Frame('key', 'value', length: 4, offset: 0)]),
          throwsA(isA<FileSystemException>()),
        ),
        createFile: (_) => compactFile,
      );

      verify(compactRaf.close).called(1);
      verify(compactFile.delete).called(1);
      verifyNever(() => compactFile.rename(any()));
    });

    group('.compact() rename handling', () {
      ({
        StorageBackendVm backend,
        MockFile file,
        MockFile compactFile,
      }) setupCompactMocks({required bool isWindows}) {
        final file = MockFile();
        final readRaf = MockRandomAccessFile();
        final writeRaf = MockRandomAccessFile();
        final compactFile = MockFile();
        final compactRaf = MockRandomAccessFile();

        when(() => file.path).thenReturn('box.hive');
        when(file.open).thenAnswer((_) async => readRaf);
        when(() => file.open(mode: FileMode.writeOnlyAppend))
            .thenAnswer((_) async => writeRaf);
        when(writeRaf.length).thenAnswer((_) async => 4);
        when(() => readRaf.setPosition(any())).thenAnswer((_) async => readRaf);
        when(() => readRaf.readInto(any(), any(), any()))
            .thenAnswer((_) async => 4);
        returnFutureVoid(when(readRaf.close));
        returnFutureVoid(when(writeRaf.close));

        when(() => compactFile.open(mode: FileMode.write))
            .thenAnswer((_) async => compactRaf);
        when(() => compactRaf.writeFrom(any()))
            .thenAnswer((_) async => compactRaf);
        when(compactRaf.flush).thenAnswer((_) async => compactRaf);
        returnFutureVoid(when(compactRaf.close));
        when(compactFile.delete).thenAnswer((_) async => compactFile);

        final backend = _getBackend(
          file: file,
          readRaf: readRaf,
          writeRaf: writeRaf,
          isWindows: isWindows,
        );
        return (backend: backend, file: file, compactFile: compactFile);
      }

      test(
          'retries Windows transient lock errors (5 and 32) until rename succeeds',
          () async {
        final (:backend, :file, :compactFile) =
            setupCompactMocks(isWindows: true);
        var attempts = 0;
        when(() => compactFile.rename('box.hive')).thenAnswer((_) async {
          attempts++;
          if (attempts == 1) {
            throw const FileSystemException(
              'rename failed',
              'box.hive',
              OSError('access denied', 5),
            );
          }
          if (attempts == 2) {
            throw const FileSystemException(
              'rename failed',
              'box.hive',
              OSError('sharing violation', 32),
            );
          }
          return file;
        });

        final frame = Frame('key', 'value', length: 4, offset: 42);
        await IOOverrides.runZoned(
          () => backend.compact([frame]),
          createFile: (_) => compactFile,
        );

        verify(() => compactFile.rename('box.hive')).called(3);
        verifyNever(compactFile.delete);
        expect(frame.offset, 0);
        expect(backend.supportsCompaction, isTrue);
      });

      test('rethrows after 5 Windows transient lock errors', () async {
        final (:backend, :file, :compactFile) =
            setupCompactMocks(isWindows: true);
        when(() => compactFile.rename('box.hive')).thenAnswer(
          (_) async => throw const FileSystemException(
            'rename failed',
            'box.hive',
            OSError('access denied', 5),
          ),
        );

        await IOOverrides.runZoned(
          () => expectLater(
            () =>
                backend.compact([Frame('key', 'value', length: 4, offset: 0)]),
            throwsA(isA<FileSystemException>()),
          ),
          createFile: (_) => compactFile,
        );

        verify(() => compactFile.rename('box.hive')).called(5);
        verify(compactFile.delete).called(1);
        verify(file.open).called(1);
        verify(() => file.open(mode: FileMode.writeOnlyAppend)).called(1);
      });

      test('does not retry non-Windows errno 5 or Windows non-transient errors',
          () async {
        for (final (:isWindows, :osError) in [
          (isWindows: false, osError: const OSError('access denied', 5)),
          (isWindows: true, osError: const OSError('not found', 2)),
        ]) {
          final (:backend, :file, :compactFile) =
              setupCompactMocks(isWindows: isWindows);
          when(() => compactFile.rename('box.hive')).thenAnswer(
            (_) async => throw FileSystemException(
              'rename failed',
              'box.hive',
              osError,
            ),
          );

          await IOOverrides.runZoned(
            () => expectLater(
              () => backend
                  .compact([Frame('key', 'value', length: 4, offset: 0)]),
              throwsA(isA<FileSystemException>()),
            ),
            createFile: (_) => compactFile,
          );

          verify(() => compactFile.rename('box.hive')).called(1);
          verify(compactFile.delete).called(1);
          verify(file.open).called(1);
          verify(() => file.open(mode: FileMode.writeOnlyAppend)).called(1);
        }
      });

      test('keeps the original box on Windows cross-device error (17)',
          () async {
        final dir = await getTempDir();
        addTearDown(() => dir.delete(recursive: true));
        final file = File(path.join(dir.path, 'box.hive'));
        final old = getFrameBytes([Frame('key', 'old')]);
        final live = getFrameBytes([Frame('key', 'value')]);
        final original = [...old, ...live];
        await file.writeAsBytes(original);
        final backend = _getBackend(file: file, isWindows: true)
          ..registry = TypeRegistryImpl.nullImpl;
        await backend.open();
        addTearDown(backend.close);

        final temp = File(path.join(dir.path, 'box.hivec'));
        final compactFile = MockFile();
        when(() => compactFile.open(mode: FileMode.write))
            .thenAnswer((_) => temp.open(mode: FileMode.write));
        when(compactFile.delete).thenAnswer((_) => temp.delete());
        when(() => compactFile.rename(file.path)).thenThrow(
          const FileSystemException(
            'rename failed',
            'box.hive',
            OSError('not same device', 17),
          ),
        );

        final frame =
            Frame.lazy('key', length: live.length, offset: old.length);
        await IOOverrides.runZoned(
          () => backend.compact([frame]),
          createFile: (_) => compactFile,
        );

        verify(() => compactFile.rename(file.path)).called(1);
        expect(await temp.exists(), isFalse);
        expect(await file.readAsBytes(), original);
        expect(backend.supportsCompaction, isFalse);
        expect(frame.offset, old.length);
        expect(backend.writeOffset, original.length);
        expect(await backend.readValue(frame), 'value');
        expect(await backend.writeRaf.length(), original.length);
      });

      test('rethrows cross-device error (17) on non-Windows', () async {
        final (:backend, :file, :compactFile) =
            setupCompactMocks(isWindows: false);
        when(() => compactFile.rename('box.hive')).thenAnswer(
          (_) async => throw const FileSystemException(
            'rename failed',
            'box.hive',
            OSError('not same device', 17),
          ),
        );

        await IOOverrides.runZoned(
          () => expectLater(
            () =>
                backend.compact([Frame('key', 'value', length: 4, offset: 42)]),
            throwsA(isA<FileSystemException>()),
          ),
          createFile: (_) => compactFile,
        );

        verify(() => compactFile.rename('box.hive')).called(1);
        verify(compactFile.delete).called(1);
        verify(file.open).called(1);
        verify(() => file.open(mode: FileMode.writeOnlyAppend)).called(1);
        expect(backend.supportsCompaction, isTrue);
      });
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
