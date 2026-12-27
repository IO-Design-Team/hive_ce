import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/src/crypto/crc32.dart';
import 'package:hive_ce_flutter/src/zlib/zlib.dart';
import 'package:test/test.dart';

void main() {
  final sample = Uint8List.fromList(List<int>.generate(256, (i) => i));

  late int fullBaseline;
  late int partialBaseline;
  late int sliceBaseline;
  late int seededSliceBaseline;
  late int chainedBaseline;
  Crc32Accelerator? previousAccelerator;

  setUpAll(() {
    previousAccelerator = Crc32.nativeCompute;
    Crc32.nativeCompute = null;

    fullBaseline = Crc32.compute(sample);
    partialBaseline = Crc32.compute(sample, length: 64);
    sliceBaseline = Crc32.compute(sample, offset: 37, length: 91);
    seededSliceBaseline = Crc32.compute(
      sample,
      crc: 0x12345678,
      offset: 37,
      length: 91,
    );
    final firstHalf = Crc32.compute(sample, length: 128);
    chainedBaseline = Crc32.compute(
      sample,
      crc: firstHalf,
      offset: 128,
      length: 128,
    );

    useZlibCrc32();
  });

  tearDownAll(() {
    Crc32.nativeCompute = previousAccelerator;
  });

  group('useZlibCrc32()', () {
    test('installs native accelerator on platforms with a C compiler', () {
      if (!Platform.isWindows) {
        expect(Crc32.nativeCompute, isNotNull);
      }
    });

    test(
      'matches pure-Dart baseline for offset 0 full and partial buffers',
      () {
        expect(Crc32.compute(sample), fullBaseline);
        expect(Crc32.compute(sample, length: 64), partialBaseline);
      },
    );

    test('matches pure-Dart baseline for non-zero offset and seed crc', () {
      expect(Crc32.compute(sample, offset: 37, length: 91), sliceBaseline);
      expect(
        Crc32.compute(sample, crc: 0x12345678, offset: 37, length: 91),
        seededSliceBaseline,
      );
      final firstHalf = Crc32.compute(sample, length: 128);
      expect(
        Crc32.compute(sample, crc: firstHalf, offset: 128, length: 128),
        chainedBaseline,
      );
      expect(chainedBaseline, fullBaseline);
    });
  });
}
