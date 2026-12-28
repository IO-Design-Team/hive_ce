@TestOn('vm')
library;

import 'dart:io';

import 'package:hive_ce/src/backend/vm/file_replace.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../../common.dart';
import '../../mocks.dart';

FileSystemException _fsError(int code) =>
    FileSystemException('err', '', OSError('err', code));

void main() {
  tearDown(() => isWindowsOverride = null);

  group('file_replace', () {
    test('retries transient Windows errors and rethrows when exhausted',
        () async {
      isWindowsOverride = true;
      final file = MockFile();
      var calls = 0;
      when(file.delete).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw _fsError(5);
        if (calls == 2) throw _fsError(32);
        return file;
      });

      await deleteFileWithRetry(file);
      expect(calls, 3);

      when(file.delete).thenThrow(_fsError(32));
      await expectLater(
        () => deleteFileWithRetry(file),
        throwsA(isA<FileSystemException>()),
      );
      await deleteFileBestEffort(file);
    });

    test('cross-device fallback retries rename after deleteTarget', () async {
      isWindowsOverride = true;
      final source = MockFile();
      final target = MockFile();
      when(() => target.path).thenReturn('box.hive');

      var attempts = 0;
      var deleted = false;
      when(() => source.rename('box.hive')).thenAnswer((_) async {
        if (++attempts == 1) throw _fsError(17);
        return target;
      });

      final result = await replaceFile(
        source,
        target,
        deleteTarget: () async => deleted = true,
      );
      expect(result, target);
      expect(deleted, isTrue);
      expect(attempts, 2);
    });

    test('cross-device fallback stream-copies and cleans up partial target',
        () async {
      isWindowsOverride = false;
      final source = MockFile();
      final target = MockFile();
      final sourceRaf = MockRandomAccessFile();
      final targetRaf = MockRandomAccessFile();
      when(() => target.path).thenReturn('box.hive');
      when(() => source.rename('box.hive')).thenThrow(_fsError(18));
      when(source.open).thenAnswer((_) async => sourceRaf);
      when(() => target.open(mode: FileMode.write))
          .thenAnswer((_) async => targetRaf);
      when(() => targetRaf.writeFrom(any())).thenAnswer((_) async => targetRaf);
      when(targetRaf.flush).thenAnswer((_) async => targetRaf);
      returnFutureVoid(when(targetRaf.close));
      returnFutureVoid(when(sourceRaf.close));
      when(source.delete).thenAnswer((_) async => source);
      when(target.delete).thenAnswer((_) async => target);

      var reads = 0;
      when(() => sourceRaf.readInto(any(), any(), any())).thenAnswer((i) async {
        final buf = i.positionalArguments[0] as List<int>;
        if (reads++ == 0) return buf.length;
        if (reads == 2) return 4;
        return 0;
      });

      final result = await replaceFile(
        source,
        target,
        deleteTarget: () async {},
      );
      expect(result, target);
      verify(targetRaf.flush).called(1);
      verify(source.delete).called(1);

      // Copy failure closes handles, removes partial target, and keeps source.
      clearInteractions(source);
      clearInteractions(target);
      reads = 0;
      when(() => targetRaf.writeFrom(any()))
          .thenThrow(const FileSystemException('disk full'));
      when(targetRaf.close).thenThrow(const FileSystemException('close fail'));

      await expectLater(
        () => replaceFile(source, target),
        throwsA(isA<FileSystemException>()),
      );
      verify(target.delete).called(1);
      verifyNever(source.delete);
    });
  });
}
