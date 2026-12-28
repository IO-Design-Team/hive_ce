/// Hooks for platform packages that integrate with Hive CE.
library;

import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/crypto/crc32.dart';
import 'package:hive_ce/src/crypto/hive_aes_cipher.dart';

export 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart'
    show Aes256CbcAccelerator, Aes256CbcOperation;
export 'package:hive_ce/src/crypto/crc32.dart' show Crc32Accelerator;
export 'package:hive_ce/src/crypto/hive_aes_cipher.dart'
    show SecureRandomBytesAccelerator;

/// Installs [accelerator] in the current isolate for unsigned 32-bit seeds.
///
/// The default `IsolatedHive` worker inherits the installed accelerator when
/// it starts. Pass a top-level or static function and install it before
/// initializing `IsolatedHive`. Hive CE handles other seeds in Dart.
void installCrc32Accelerator(Crc32Accelerator accelerator) {
  Crc32.nativeCompute = accelerator;
}

/// Installs [accelerator] in the current isolate for AES-256-CBC encryption
/// and decryption with PKCS7 padding. Optionally supply [fillRandomBytes]
/// to generate cryptographically secure IVs for [HiveAesCipher].
///
/// The default `IsolatedHive` worker inherits the installed accelerator when
/// it starts. Pass an accelerator with top-level or static functions and
/// install it before initializing `IsolatedHive`.
void installAes256CbcAccelerator(
  Aes256CbcAccelerator accelerator, {
  SecureRandomBytesAccelerator? fillRandomBytes,
}) {
  AesCbcPkcs7.nativeCrypt = accelerator;
  HiveAesCipher.nativeFillRandomBytes = fillRandomBytes;
}
