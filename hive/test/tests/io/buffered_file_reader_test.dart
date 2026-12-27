@TestOn('vm')
library;

import 'package:hive_ce/src/io/buffered_file_reader.dart';
import 'package:hive_ce/src/io/file_io.dart';
import 'package:test/test.dart';

import '../common.dart';

Future<BufferedFileReader> openReader(
  List<int> bytes, [
  int chunkSize = BufferedFileReader.defaultChunkSize,
]) async {
  final file = await getTempFile(bytes);
  final raf = await file.open();
  return BufferedFileReader(raf, chunkSize);
}

void main() {
  group('BufferedFileReader', () {
    test('constructor creates buffer with correct size', () async {
      var reader = await openReader([]);
      expect(reader.buffer.length, BufferedFileReader.defaultChunkSize);
      await reader.file.close();

      reader = await openReader([], 10);
      expect(reader.buffer.length, 10);
      await reader.file.close();
    });

    group('.skip()', () {
      test('increases offset', () async {
        final reader = await openReader([1, 2, 3, 4, 5]);
        await reader.loadBytes(5);
        expect(reader.remainingInBuffer, 5);
        expect(reader.offset, 0);

        reader.skip(2);
        expect(reader.remainingInBuffer, 3);
        expect(reader.offset, 2);

        reader.skip(3);
        expect(reader.remainingInBuffer, 0);
        expect(reader.offset, 5);

        await reader.file.close();
      });

      test('fails if not enough bytes available', () async {
        final reader = await openReader([1, 2, 3]);
        await reader.loadBytes(5);
        expect(reader.remainingInBuffer, 3);
        expect(reader.offset, 0);

        expect(() => reader.skip(4), throwsA(anything));

        await reader.file.close();
      });
    });

    group('.viewBytes()', () {
      test('returns a view with the requested size', () async {
        final reader = await openReader([1, 2, 3, 4, 5]);
        await reader.loadBytes(5);
        expect(reader.offset, 0);

        expect(reader.viewBytes(2), [1, 2]);
        expect(reader.offset, 2);

        expect(reader.viewBytes(3), [3, 4, 5]);
        expect(reader.offset, 5);

        await reader.file.close();
      });

      test('fails if not enough bytes available', () async {
        final reader = await openReader([1, 2, 3, 4, 5]);
        await reader.loadBytes(5);

        expect(() => reader.viewBytes(6), throwsA(anything));

        await reader.file.close();
      });
    });

    group('.loadBytes()', () {
      test('returns remaining bytes if enough bytes available', () async {
        final reader = await openReader([1, 2, 3, 4, 5], 3);
        expect(await reader.loadBytes(3), 3);
        expect(await reader.loadBytes(2), 3);

        expect(reader.viewBytes(2), [1, 2]);
        expect(reader.viewBytes(1), [3]);

        await reader.file.close();
      });

      test('increases the buffer if it is too small', () async {
        final reader = await openReader([1, 2, 3, 4, 5], 2);
        await reader.loadBytes(2);
        expect(reader.viewBytes(2), [1, 2]);

        expect(await reader.loadBytes(3), 3);
        expect(reader.viewBytes(3), [3, 4, 5]);

        await reader.file.close();
      });

      test('copies unused bytes', () async {
        final reader = await openReader([1, 2, 3, 4, 5, 6, 7], 3);
        await reader.loadBytes(3);
        expect(reader.viewBytes(1), [1]);

        expect(await reader.loadBytes(1), 2);
        expect(await reader.loadBytes(3), 3);
        expect(reader.viewBytes(2), [2, 3]);
        expect(await reader.loadBytes(5), 4);
        expect(reader.viewBytes(3), [4, 5, 6]);

        await reader.file.close();
      });
    });

    group('.seekTo()', () {
      test('seeks forward past buffer without growing buffer', () async {
        final reader = await openReader(List.generate(100, (i) => i), 10);
        await reader.loadBytes(5);
        expect(reader.viewBytes(3), [0, 1, 2]);

        await reader.seekTo(80);
        expect(reader.offset, 80);
        expect(reader.remainingInBuffer, 0);
        expect(reader.buffer.length, 10);

        expect(await reader.loadBytes(5), 10);
        expect(reader.viewBytes(5), [80, 81, 82, 83, 84]);
        expect(reader.buffer.length, 10);

        await reader.file.close();
      });
    });

    test('BufferedFileReader with FileIo.sync loads and seeks synchronously',
        () async {
      addTearDown(() => fileIo = FileIo.async);
      fileIo = FileIo.sync;
      final file = await getTempFile(List.generate(20, (i) => i));
      final raf = file.openSync();
      final reader = BufferedFileReader(raf, 4);

      final loaded1 = reader.loadBytes(4);
      expect(loaded1, isA<int>());
      expect(loaded1, 4);
      expect(reader.viewBytes(2), [0, 1]);

      // Grows buffer and preserves unused bytes synchronously
      final loaded2 = reader.loadBytes(6);
      expect(loaded2, isA<int>());
      expect(loaded2, 6);
      expect(reader.viewBytes(6), [2, 3, 4, 5, 6, 7]);

      // Seek returns null synchronously and resets buffer
      expect(reader.seekTo(15), isNull);
      expect(reader.offset, 15);
      expect(reader.remainingInBuffer, 0);
      expect(reader.loadBytes(5), 5);
      expect(reader.viewBytes(5), [15, 16, 17, 18, 19]);

      raf.closeSync();
    });
  });
}
