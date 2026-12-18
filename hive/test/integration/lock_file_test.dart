@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:hive_ce/src/hive_impl.dart';
import 'package:test/test.dart';

import '../tests/common.dart';

void main() {
  test('failed opens do not release the lock of another process', () async {
    final dir = await getTempDir();
    final holder = await Process.start(
      Platform.resolvedExecutable,
      ['test/util/hold_box_open.dart', dir.path],
    );
    addTearDown(holder.kill);
    final output = await holder.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    expect(output, 'open');

    final hive = HiveImpl()..init(dir.path);
    for (var i = 0; i < 2; i++) {
      await expectLater(
        hive.openBox('box'),
        throwsA(isA<FileSystemException>()),
      );
    }

    await holder.stdin.close();
    expect(await holder.exitCode, 0);

    final box = await hive.openBox('box');
    await box.close();
  });
}
