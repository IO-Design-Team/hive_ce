import 'dart:typed_data';

import 'package:hive_ce/src/crypto/aes_engine.dart';
import 'package:meta/meta.dart';

/// Native cryptographically secure random byte generator.
///
/// Fills [out] completely with cryptographically secure random bytes.
typedef SecureRandomBytesAccelerator = void Function(Uint8List out);

/// Native AES-256-CBC with PKCS7 padding encrypt or decrypt operation.
///
/// [key] is 32 bytes and [iv] is 16 bytes. Processes [inpLength] bytes from
/// [inp] starting at [inpOff], writes the result into [out] starting at
/// [outOff], and returns the number of bytes written.
///
/// The callback must treat [key], [iv], and [inp] as read-only. [inp] and
/// [out] do not overlap. [out] has at least
/// `inpLength + 16 - (inpLength % 16)` bytes available from [outOff] when
/// encrypting, and at least [inpLength] bytes available when decrypting.
///
/// Decryption callbacks must throw [ArgumentError] on invalid ciphertext
/// length or PKCS7 padding.
typedef Aes256CbcOperation = int Function(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
);

/// Native AES-256-CBC with PKCS7 padding accelerator.
///
/// Pass top-level or static functions for [encrypt] and [decrypt] so the
/// accelerator can be sent to the default `IsolatedHive` worker isolate.
@immutable
final class Aes256CbcAccelerator {
  /// Creates an AES-256-CBC accelerator with [encrypt] and [decrypt]
  /// callbacks.
  const Aes256CbcAccelerator({
    required this.encrypt,
    required this.decrypt,
  });

  /// Encrypts plaintext with AES-256-CBC and PKCS7 padding.
  final Aes256CbcOperation encrypt;

  /// Decrypts ciphertext with AES-256-CBC and validates/strips PKCS7 padding.
  final Aes256CbcOperation decrypt;
}

/// AES CBC implementation with PKCS7 padding
@immutable
class AesCbcPkcs7 {
  static final _lastInputBlockBuffer = Uint8List(16);

  /// Optional native AES-256-CBC accelerator installed via
  /// `installAes256CbcAccelerator`.
  static Aes256CbcAccelerator? nativeCrypt;

  /// Optional native CSPRNG accelerator installed via
  /// `installAes256CbcAccelerator`.
  static SecureRandomBytesAccelerator? nativeFillRandomBytes;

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
      return native.encrypt(_keyBytes, iv, inp, inpOff, inpLength, out, outOff);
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
      return native.decrypt(_keyBytes, iv, inp, inpOff, inpLength, out, outOff);
    }

    if (inpLength < aesBlockSize || inpLength % aesBlockSize != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    final inputBlocks = inpLength ~/ aesBlockSize;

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
    if (lastDecryptedByte == 0 || lastDecryptedByte > aesBlockSize) {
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
