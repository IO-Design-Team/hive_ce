import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/crypto/crc32.dart';
import 'package:hive_ce/src/crypto/hive_cipher.dart';
import 'package:meta/meta.dart';

/// Native cryptographically secure random byte generator.
///
/// Fills [out] completely with cryptographically secure random bytes.
typedef SecureRandomBytesAccelerator = void Function(Uint8List out);

/// Default encryption algorithm. Uses AES256 CBC with PKCS7 padding.
@immutable
class HiveAesCipher implements HiveCipher {
  static const _ivBatchBytes = 4096;

  static final _ivRandom = Random.secure();

  /// Optional native CSPRNG accelerator installed via
  /// `installAes256CbcAccelerator`.
  static SecureRandomBytesAccelerator? nativeFillRandomBytes;

  static var _ivPool = Uint8List(0);
  static var _ivPoolOffset = 0;
  static SecureRandomBytesAccelerator? _ivPoolAccelerator;

  late final AesCbcPkcs7 _cipher;

  late final int _keyCrc;

  /// Create a cipher with the given [key].
  HiveAesCipher(List<int> key) {
    if (key.length != 32 || key.any((it) => it < 0 || it > 255)) {
      throw ArgumentError(
        'The encryption key has to be a 32 byte (256 bit) array.',
      );
    }

    final keyBytes = Uint8List.fromList(key);
    _cipher = AesCbcPkcs7(keyBytes);
    _keyCrc = Crc32.compute(sha256.convert(keyBytes).bytes as Uint8List);
  }

  @override
  int calculateKeyCrc() => _keyCrc;

  @override
  int decrypt(
    Uint8List inp,
    int inpOff,
    int inpLength,
    Uint8List out,
    int outOff,
  ) {
    final iv = Uint8List.sublistView(inp, inpOff, inpOff + 16);

    return _cipher.decrypt(iv, inp, inpOff + 16, inpLength - 16, out, outOff);
  }

  /// Generates a random initialization vector (internal)
  @visibleForTesting
  Uint8List generateIv() {
    final fill = nativeFillRandomBytes;
    if (fill != null) {
      if (!identical(_ivPoolAccelerator, fill) ||
          _ivPoolOffset + 16 > _ivPool.length) {
        final pool = Uint8List(_ivBatchBytes);
        fill(pool);
        _ivPool = pool;
        _ivPoolOffset = 0;
        _ivPoolAccelerator = fill;
      }
      final offset = _ivPoolOffset;
      _ivPoolOffset = offset + 16;
      // Keep the remaining IVs private, even through the returned buffer.
      return _ivPool.sublist(offset, offset + 16);
    }

    final iv = Uint8List(16);
    final words = iv.buffer.asUint32List();
    for (var i = 0; i < words.length; i++) {
      words[i] = _ivRandom.nextInt(0x100000000);
    }
    return iv;
  }

  @override
  int encrypt(
    Uint8List inp,
    int inpOff,
    int inpLength,
    Uint8List out,
    int outOff,
  ) {
    final iv = generateIv();
    out.setRange(outOff, outOff + 16, iv);

    final len = _cipher.encrypt(iv, inp, inpOff, inpLength, out, outOff + 16);

    return len + 16;
  }

  @override
  int maxEncryptedSize(Uint8List inp) {
    return inp.length + 32; // 16 IV + 16 extra for padding
  }
}
