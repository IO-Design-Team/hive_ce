@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:hive_ce/src/io/buffered_file_writer.dart';
import 'package:hive_ce/src/io/file_io.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../mocks.dart';

void main() {
  group('BufferedFileWriter', () {
    test('.write()', () async {
      final file = MockRandomAccessFile();
      final writer = BufferedFileWriter(file, 10);

      expect(writer.write([]), isNull);
      expect(writer.write([1, 2, 3, 4, 5, 6]), isNull);
      expect(writer.write([7, 8, 9]), isNull);
      verifyZeroInteractions(file);

      when(() => file.writeFrom(any())).thenAnswer((i) => Future.value(file));
      await expectLater(writer.write([10]), completes);
      verify(() => file.writeFrom([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

      expect(writer.flush(), isNull);
      verifyNoMoreInteractions(file);

      final oversized = Uint8List(11);
      await expectLater(writer.write(oversized), completes);
      verify(() => file.writeFrom(oversized));
    });

    test('flush()', () async {
      final file = MockRandomAccessFile();
      when(() => file.writeFrom(any())).thenAnswer((i) => Future.value(file));
      final writer = BufferedFileWriter(file, 10);

      expect(writer.flush(), isNull);
      verifyZeroInteractions(file);

      expect(writer.write([1, 2, 3]), isNull);
      await expectLater(writer.flush(), completes);
      verify(() => file.writeFrom([1, 2, 3]));

      expect(writer.flush(), isNull);
      verifyNoMoreInteractions(file);
    });

    test('flushes on overflow and copies buffered input', () async {
      final file = MockRandomAccessFile();
      final written = <List<int>>[];
      when(() => file.writeFrom(any())).thenAnswer((i) async {
        written.add(List<int>.from(i.positionalArguments.first as List<int>));
        return file;
      });
      final writer = BufferedFileWriter(file, 10);

      await writer.write([1, 2, 3, 4, 5, 6]);
      await writer.write([7, 8, 9, 10, 11]);
      await writer.write([12, 13, 14, 15, 16]);
      await writer.write([17, 18]);
      await writer.write([19, 20, 21, 22, 23, 24, 25, 26, 27, 28]);

      final input = Uint8List.fromList([29, 30, 31]);
      await writer.write(input);
      input.fillRange(0, 3, 0);
      await writer.flush();

      expect(
        written,
        [
          [1, 2, 3, 4, 5, 6],
          [7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
          [17, 18],
          [19, 20, 21, 22, 23, 24, 25, 26, 27, 28],
          [29, 30, 31],
        ],
      );
    });

    test('BufferedFileWriter with FileIo.sync writes and flushes synchronously',
        () {
      addTearDown(() => fileIo = FileIo.async);
      fileIo = FileIo.sync;
      final file = MockRandomAccessFile();
      final written = <List<int>>[];
      when(() => file.writeFromSync(any())).thenAnswer((i) {
        written.add(List<int>.from(i.positionalArguments.first as List<int>));
      });
      final writer = BufferedFileWriter(file, 10);

      expect(writer.flush(), isNull);
      expect(writer.write([1, 2, 3, 4, 5, 6]), isNull);
      expect(written, isEmpty);

      // Overflow flushes buffered bytes then buffers the new chunk
      expect(writer.write([7, 8, 9, 10, 11]), isNull);
      // Exact fill flushes synchronously
      expect(writer.write([12, 13, 14, 15, 16]), isNull);
      // Oversized payload writes directly
      expect(writer.write(List.generate(12, (i) => i)), isNull);
      // Explicit flush writes remaining buffered bytes
      expect(writer.write([99, 100]), isNull);
      expect(writer.flush(), isNull);

      expect(written, [
        [1, 2, 3, 4, 5, 6],
        [7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
        List.generate(12, (i) => i),
        [99, 100],
      ]);
    });
  });
}
