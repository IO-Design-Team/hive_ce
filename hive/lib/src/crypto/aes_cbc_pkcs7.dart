import 'dart:typed_data';

import 'package:hive_ce/src/crypto/aes_engine.dart';
import 'package:meta/meta.dart';

/// Native AES-256-CBC with PKCS7 padding accelerator.
///
/// [key] is 32 bytes and [iv] is 16 bytes. Processes [inpLength] bytes from
/// [inp] starting at [inpOff], writes the result into [out] starting at
/// [outOff], and returns the number of bytes written.
///
/// Throws [ArgumentError] on invalid ciphertext length or padding when
/// decrypting.
typedef Aes256CbcAccelerator = int Function(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff, {
  required bool encrypt,
});

/// AES CBC implementation with PKCS7 padding
@immutable
class AesCbcPkcs7 {
  static final _lastInputBlockBuffer = Uint8List(16);

  /// Optional native AES-256-CBC accelerator installed via
  /// `installAes256CbcAccelerator`.
  static Aes256CbcAccelerator? nativeCrypt;

  final Uint8List _keyBytes;

  late final List<Uint32List> _encryptionKey =
      AesEngine.generateWorkingKey(_keyBytes, true);
  late final List<Uint32List> _decryptionKey =
      AesEngine.generateWorkingKey(_keyBytes, false);

  /// Not part of public API
  AesCbcPkcs7(this._keyBytes);

  /// Not part of public API
  int encrypt(
    Uint8List iv,
    Uint8List inp,
    int inpOff,
    int inpLength,
    Uint8List out,
    int outOff,
  ) {
    final native = nativeCrypt;
    if (native != null) {
      return native(
        _keyBytes,
        iv,
        inp,
        inpOff,
        inpLength,
        out,
        outOff,
        encrypt: true,
      );
    }

    final cbcV = Uint8List.fromList(iv);

    final inputBlocks = (inpLength + aesBlockSize) ~/ aesBlockSize;
    final remaining = inpLength % aesBlockSize;

    var offset = 0;
    for (var i = 0; i < inputBlocks - 1; i++) {
      // XOR the cbcV and the input, then encrypt the cbcV
      for (var i = 0; i < aesBlockSize; i++) {
        cbcV[i] ^= inp[inpOff + offset + i];
      }

      AesEngine.encryptBlock(_encryptionKey, cbcV, 0, out, outOff + offset);

      // copy ciphertext to cbcV
      cbcV.setRange(0, aesBlockSize, out, outOff + offset);
      offset += aesBlockSize;
    }

    final lastInputBlock = _lastInputBlockBuffer;
    lastInputBlock.setRange(0, remaining, inp, inpOff + offset);
    lastInputBlock.fillRange(remaining, aesBlockSize, aesBlockSize - remaining);

    for (var i = 0; i < aesBlockSize; i++) {
      cbcV[i] ^= lastInputBlock[i];
    }
    AesEngine.encryptBlock(_encryptionKey, cbcV, 0, out, outOff + offset);

    return offset + aesBlockSize;
  }

  /// Not part of public API
  int decrypt(
    Uint8List iv,
    Uint8List inp,
    int inpOff,
    int inpLength,
    Uint8List out,
    int outOff,
  ) {
    final native = nativeCrypt;
    if (native != null) {
      return native(
        _keyBytes,
        iv,
        inp,
        inpOff,
        inpLength,
        out,
        outOff,
        encrypt: false,
      );
    }

    final inputBlocks = (inpLength + aesBlockSize - 1) ~/ aesBlockSize;

    var offset = 0;

    AesEngine.decryptBlock(_decryptionKey, inp, inpOff, out, outOff);
    for (var i = 0; i < aesBlockSize; i++) {
      out[outOff + i] ^= iv[i];
    }
    offset += aesBlockSize;

    for (var i = 0; i < inputBlocks - 1; i++) {
      AesEngine.decryptBlock(
        _decryptionKey,
        inp,
        inpOff + offset,
        out,
        outOff + offset,
      );
      for (var i = 0; i < aesBlockSize; i++) {
        out[outOff + offset + i] ^= inp[inpOff - aesBlockSize + offset + i];
      }
      offset += aesBlockSize;
    }

    final lastDecryptedByte = out[outOff + offset - 1];
    if (lastDecryptedByte > aesBlockSize) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    for (var i = 0; i < lastDecryptedByte; i++) {
      if (out[outOff + offset - i - 1] != lastDecryptedByte) {
        throw ArgumentError('Invalid or corrupted pad block');
      }
    }

    return offset - lastDecryptedByte;
  }
}
