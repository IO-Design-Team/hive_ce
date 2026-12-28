import 'dart:ffi';
import 'dart:typed_data';

import 'package:hive_ce/hive.dart';

@Native<UnsignedLong Function(UnsignedLong, Pointer<Uint8>, UnsignedInt)>(
  symbol: 'crc32',
  isLeaf: true,
)
external int _crc32(int crc, Pointer<Uint8> buf, int len);

int _compute(Uint8List bytes, int crc, int offset, int length) {
  final buf = offset == 0 && length >= 0 && length <= bytes.length
      ? bytes
      : Uint8List.sublistView(bytes, offset, offset + length);
  return _crc32(crc, buf.address, length);
}

/// Computes Hive checksums with zlib if it is available
void useZlibCrc32() {
  try {
    _crc32(0, nullptr, 0);
  } catch (_) {
    return;
  }
  installCrc32Accelerator(_compute);
}
