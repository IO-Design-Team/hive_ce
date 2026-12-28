import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:hive_ce/hive.dart';

// --- Apple CommonCrypto (libSystem.B.dylib) ---

@Native<
  Int32 Function(
    Uint32 op,
    Uint32 alg,
    Uint32 options,
    Pointer<Uint8> key,
    Size keyLength,
    Pointer<Uint8> iv,
    Pointer<Uint64> cryptorRef,
  )
>(symbol: 'CCCryptorCreate', isLeaf: true)
external int _ccCreate(
  int op,
  int alg,
  int options,
  Pointer<Uint8> key,
  int keyLength,
  Pointer<Uint8> iv,
  Pointer<Uint64> cryptorRef,
);

@Native<Int32 Function(Pointer<Void> cryptorRef, Pointer<Uint8> iv)>(
  symbol: 'CCCryptorReset',
  isLeaf: true,
)
external int _ccReset(Pointer<Void> cryptorRef, Pointer<Uint8> iv);

@Native<
  Int32 Function(
    Pointer<Void> cryptorRef,
    Pointer<Uint8> dataIn,
    Size dataInLength,
    Pointer<Uint8> dataOut,
    Size dataOutAvailable,
    Pointer<Uint64> dataOutMoved,
  )
>(symbol: 'CCCryptorUpdate', isLeaf: true)
external int _ccUpdate(
  Pointer<Void> cryptorRef,
  Pointer<Uint8> dataIn,
  int dataInLength,
  Pointer<Uint8> dataOut,
  int dataOutAvailable,
  Pointer<Uint64> dataOutMoved,
);

@Native<Int32 Function(Pointer<Void> cryptorRef)>(
  symbol: 'CCCryptorRelease',
  isLeaf: true,
)
external int _ccRelease(Pointer<Void> cryptorRef);

@Native<Void Function(Pointer<Uint8> buf, Size nbytes)>(
  symbol: 'arc4random_buf',
  isLeaf: true,
)
external void _arc4randomBuf(Pointer<Uint8> buf, int nbytes);

// --- Windows CNG (bcrypt.dll) ---

@Native<
  Int32 Function(
    Pointer<Void> hAlgorithm,
    Pointer<Uint64> phKey,
    Pointer<Uint8> pbKeyObject,
    Uint32 cbKeyObject,
    Pointer<Uint8> pbSecret,
    Uint32 cbSecret,
    Uint32 dwFlags,
  )
>(symbol: 'BCryptGenerateSymmetricKey', isLeaf: true)
external int _bcryptGenerateSymmetricKey(
  Pointer<Void> hAlgorithm,
  Pointer<Uint64> phKey,
  Pointer<Uint8> pbKeyObject,
  int cbKeyObject,
  Pointer<Uint8> pbSecret,
  int cbSecret,
  int dwFlags,
);

@Native<Int32 Function(Pointer<Void> hKey)>(
  symbol: 'BCryptDestroyKey',
  isLeaf: true,
)
external int _bcryptDestroyKey(Pointer<Void> hKey);

@Native<
  Int32 Function(
    Pointer<Void> hKey,
    Pointer<Uint8> pbInput,
    Uint32 cbInput,
    Pointer<Void> pPaddingInfo,
    Pointer<Uint8> pbIV,
    Uint32 cbIV,
    Pointer<Uint8> pbOutput,
    Uint32 cbOutput,
    Pointer<Uint32> pcbResult,
    Uint32 dwFlags,
  )
>(symbol: 'BCryptEncrypt', isLeaf: true)
external int _bcryptEncrypt(
  Pointer<Void> hKey,
  Pointer<Uint8> pbInput,
  int cbInput,
  Pointer<Void> pPaddingInfo,
  Pointer<Uint8> pbIV,
  int cbIV,
  Pointer<Uint8> pbOutput,
  int cbOutput,
  Pointer<Uint32> pcbResult,
  int dwFlags,
);

@Native<
  Int32 Function(
    Pointer<Void> hKey,
    Pointer<Uint8> pbInput,
    Uint32 cbInput,
    Pointer<Void> pPaddingInfo,
    Pointer<Uint8> pbIV,
    Uint32 cbIV,
    Pointer<Uint8> pbOutput,
    Uint32 cbOutput,
    Pointer<Uint32> pcbResult,
    Uint32 dwFlags,
  )
>(symbol: 'BCryptDecrypt', isLeaf: true)
external int _bcryptDecrypt(
  Pointer<Void> hKey,
  Pointer<Uint8> pbInput,
  int cbInput,
  Pointer<Void> pPaddingInfo,
  Pointer<Uint8> pbIV,
  int cbIV,
  Pointer<Uint8> pbOutput,
  int cbOutput,
  Pointer<Uint32> pcbResult,
  int dwFlags,
);

@Native<
  Int32 Function(
    Pointer<Void> hAlgorithm,
    Pointer<Uint8> pbBuffer,
    Uint32 cbBuffer,
    Uint32 dwFlags,
  )
>(symbol: 'BCryptGenRandom', isLeaf: true)
external int _bcryptGenRandom(
  Pointer<Void> hAlgorithm,
  Pointer<Uint8> pbBuffer,
  int cbBuffer,
  int dwFlags,
);

// --- Bundled C implementation (Android / Linux) ---

@Native<
  Int32 Function(
    Int32 encrypt,
    Pointer<Uint8> key,
    Pointer<Uint8> iv,
    Pointer<Uint8> inp,
    Size inpLength,
    Pointer<Uint8> out,
    Size outAvail,
    Pointer<Uint64> outLen,
  )
>(symbol: 'hive_aes256_cbc_crypt', isLeaf: true)
external int _hiveAes256CbcCrypt(
  int encrypt,
  Pointer<Uint8> key,
  Pointer<Uint8> iv,
  Pointer<Uint8> inp,
  int inpLength,
  Pointer<Uint8> out,
  int outAvail,
  Pointer<Uint64> outLen,
);

@Native<Int32 Function(Pointer<Uint8> out, Size len)>(
  symbol: 'hive_secure_random_bytes',
  isLeaf: true,
)
external int _hiveSecureRandomBytes(Pointer<Uint8> out, int len);

// --- Shared scratch buffers and helpers ---

final _outLen = Uint64List(1);
final _outLen32 = Uint32List(1);
final _handleOut = Uint64List(1);
final _lastBlock = Uint8List(16);
final _ivScratch = Uint8List(16);
final _emptyBuf = Uint8List(1);

Uint8List _inputView(Uint8List bytes, int offset, int length) {
  if (offset == 0 && length == bytes.length) return bytes;
  return Uint8List.sublistView(bytes, offset, offset + length);
}

Uint8List _outputView(Uint8List bytes, int offset) =>
    offset == 0 ? bytes : Uint8List.sublistView(bytes, offset);

void _checkKeyAndIv(Uint8List key, Uint8List iv) {
  if (key.length != 32 || iv.length != 16) {
    throw ArgumentError('AES-256-CBC requires a 32-byte key and a 16-byte IV');
  }
}

bool _keyEquals(Uint8List a, Uint8List b) {
  for (var i = 0; i < 32; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

int _stripPkcs7Padding(Uint8List out, int outOff, int written) {
  final end = outOff + written;
  final pad = out[end - 1];
  if (pad == 0 || pad > 16) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  for (var i = 1; i < pad; i++) {
    if (out[end - 1 - i] != pad) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
  }
  return written - pad;
}

// The system libraries work without a C compiler. Only cache handles when
// the build hook could supply a correctly typed native release callback.
@Native<Void Function(Pointer<Void>)>(
  assetId: 'package:hive_ce_flutter/src/aes/release_key.c',
  symbol: 'hive_release_key',
)
external void _releaseKey(Pointer<Void> handle);

NativeFinalizer? _loadKeyFinalizer() {
  try {
    return NativeFinalizer(Native.addressOf(_releaseKey));
  } on ArgumentError {
    return null;
  }
}

final _keyFinalizer = _loadKeyFinalizer();

// Hive retains one key object per cipher. Expando lets its handles expire with
// it, even when an isolate exits. Keep a copy to detect in-place key changes.
final _encryptionKeys = Expando<_NativeKey>();
final _decryptionKeys = Expando<_NativeKey>();

@immutable
final class _NativeKey implements Finalizable {
  const _NativeKey(this.bytes, this.handle);

  final Uint8List bytes;
  final Pointer<Void> handle;

  void releaseIfUncached() {
    if (_keyFinalizer != null) return;
    if (Platform.isWindows) {
      _bcryptDestroyKey(handle);
    } else {
      _ccRelease(handle);
    }
  }
}

_NativeKey _getKey(Uint8List key, Uint8List iv, {required bool encrypt}) {
  _checkKeyAndIv(key, iv);
  // CNG uses the same key handle for both directions.
  final keys = encrypt || Platform.isWindows
      ? _encryptionKeys
      : _decryptionKeys;
  final cached = keys[key];
  if (cached != null && _keyEquals(key, cached.bytes)) return cached;
  final finalizer = _keyFinalizer;
  final status = Platform.isWindows
      ? _bcryptGenerateSymmetricKey(
          Pointer<Void>.fromAddress(0x1a1), // BCRYPT_AES_CBC_ALG_HANDLE
          _handleOut.address,
          nullptr,
          0,
          key.address,
          32,
          0,
        )
      : _ccCreate(
          encrypt ? 0 : 1, // kCCEncrypt / kCCDecrypt
          0, // kCCAlgorithmAES
          0, // raw CBC
          key.address,
          32,
          nullptr,
          _handleOut.address,
        );
  if (status != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  final entry = _NativeKey(
    Uint8List.fromList(key),
    Pointer<Void>.fromAddress(_handleOut[0]),
  );
  if (finalizer != null) {
    finalizer.attach(entry, entry.handle);
    keys[key] = entry;
  }
  return entry;
}

// --- Apple CommonCrypto implementation ---

int _encryptApple(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) {
  final inpView = _inputView(inp, inpOff, inpLength);

  final fullLen = inpLength & ~15;
  final rem = inpLength & 15;
  final total = fullLen + 16;
  final outView = _outputView(out, outOff);
  final outAvail = out.length - outOff;
  if (outAvail < total) {
    throw ArgumentError('Invalid or corrupted pad block');
  }

  final entry = _getKey(key, iv, encrypt: true);
  try {
    final ref = entry.handle;
    if (_ccReset(ref, iv.address) != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }

    if (fullLen > 0) {
      final status = _ccUpdate(
        ref,
        inpView.address,
        fullLen,
        outView.address,
        outAvail,
        _outLen.address,
      );
      if (status != 0) {
        throw ArgumentError('Invalid or corrupted pad block');
      }
    }

    if (rem > 0) {
      _lastBlock.setRange(0, rem, inp, inpOff + fullLen);
    }
    _lastBlock.fillRange(rem, 16, 16 - rem);

    final tailOut = fullLen == 0
        ? outView
        : Uint8List.sublistView(out, outOff + fullLen);
    final tailStatus = _ccUpdate(
      ref,
      _lastBlock.address,
      16,
      tailOut.address,
      outAvail - fullLen,
      _outLen.address,
    );
    if (tailStatus != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    return total;
  } finally {
    entry.releaseIfUncached();
  }
}

int _decryptApple(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) {
  if (inpLength < 16 || (inpLength & 15) != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  final inpView = _inputView(inp, inpOff, inpLength);
  final outView = _outputView(out, outOff);
  final outAvail = out.length - outOff;
  if (outAvail < inpLength) {
    throw ArgumentError('Invalid or corrupted pad block');
  }

  final entry = _getKey(key, iv, encrypt: false);
  try {
    final ref = entry.handle;
    if (_ccReset(ref, iv.address) != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }

    final status = _ccUpdate(
      ref,
      inpView.address,
      inpLength,
      outView.address,
      outAvail,
      _outLen.address,
    );
    if (status != 0 || _outLen[0] != inpLength) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    return _stripPkcs7Padding(out, outOff, inpLength);
  } finally {
    entry.releaseIfUncached();
  }
}

void _fillRandomApple(Uint8List out) {
  if (out.isEmpty) return;
  _arc4randomBuf(out.address, out.length);
}

// --- Windows CNG (bcrypt.dll) implementation ---

const _bcryptBlockPadding = 1;
const _bcryptUseSystemPreferredRng = 2;

int _encryptWindows(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) {
  final inpView = _inputView(inp, inpOff, inpLength);
  final outView = _outputView(out, outOff);
  final outAvail = out.length - outOff;
  final requiredOut = (inpLength & ~15) + 16;
  if (inpLength > 0xffffffff ||
      outAvail > 0xffffffff ||
      outAvail < requiredOut) {
    throw ArgumentError('Invalid or corrupted pad block');
  }

  final entry = _getKey(key, iv, encrypt: true);
  try {
    final handle = entry.handle;
    // BCryptEncrypt mutates pbIV in place; copy into scratch so iv stays intact.
    _ivScratch.setRange(0, 16, iv);
    final status = _bcryptEncrypt(
      handle,
      (inpLength == 0 ? _emptyBuf : inpView).address,
      inpLength,
      nullptr,
      _ivScratch.address,
      16,
      outView.address,
      outAvail,
      _outLen32.address,
      _bcryptBlockPadding,
    );
    if (status != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    return _outLen32[0];
  } finally {
    entry.releaseIfUncached();
  }
}

int _decryptWindows(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) {
  if (inpLength < 16 || (inpLength & 15) != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  final inpView = _inputView(inp, inpOff, inpLength);
  final outView = _outputView(out, outOff);
  final outAvail = out.length - outOff;
  if (inpLength > 0xffffffff || outAvail > 0xffffffff || outAvail < inpLength) {
    throw ArgumentError('Invalid or corrupted pad block');
  }

  final entry = _getKey(key, iv, encrypt: false);
  try {
    final handle = entry.handle;
    // BCryptDecrypt mutates pbIV in place; copy into scratch so iv stays intact.
    _ivScratch.setRange(0, 16, iv);
    final status = _bcryptDecrypt(
      handle,
      inpView.address,
      inpLength,
      nullptr,
      _ivScratch.address,
      16,
      outView.address,
      outAvail,
      _outLen32.address,
      0, // raw CBC; validate PKCS7 padding explicitly below
    );
    if (status != 0 || _outLen32[0] != inpLength) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    return _stripPkcs7Padding(out, outOff, inpLength);
  } finally {
    entry.releaseIfUncached();
  }
}

void _fillRandomWindows(Uint8List out) {
  if (out.isEmpty) return;
  final status = _bcryptGenRandom(
    nullptr,
    out.address,
    out.length,
    _bcryptUseSystemPreferredRng,
  );
  if (status != 0) {
    throw StateError('BCryptGenRandom failed: $status');
  }
}

// --- Android / Linux bundled C implementation ---

int _computeC(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff, {
  required bool encrypt,
}) {
  _checkKeyAndIv(key, iv);
  final status = _hiveAes256CbcCrypt(
    encrypt ? 1 : 0,
    key.address,
    iv.address,
    _inputView(inp, inpOff, inpLength).address,
    inpLength,
    _outputView(out, outOff).address,
    out.length - outOff,
    _outLen.address,
  );
  if (status != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  return _outLen[0];
}

int _encryptC(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) => _computeC(key, iv, inp, inpOff, inpLength, out, outOff, encrypt: true);

int _decryptC(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) => _computeC(key, iv, inp, inpOff, inpLength, out, outOff, encrypt: false);

void _fillRandomC(Uint8List out) {
  if (out.isEmpty) return;
  final status = _hiveSecureRandomBytes(out.address, out.length);
  if (status != 0) {
    throw StateError('Native CSPRNG failed: $status');
  }
}

// --- Accelerator descriptors & installation ---

const _appleAccelerator = Aes256CbcAccelerator(
  encrypt: _encryptApple,
  decrypt: _decryptApple,
);

const _windowsAccelerator = Aes256CbcAccelerator(
  encrypt: _encryptWindows,
  decrypt: _decryptWindows,
);

const _cAccelerator = Aes256CbcAccelerator(
  encrypt: _encryptC,
  decrypt: _decryptC,
);

/// Computes Hive AES-256-CBC encryption/decryption natively if available
void useNativeAes256Cbc() {
  final accelerator = Platform.isMacOS || Platform.isIOS
      ? _appleAccelerator
      : Platform.isWindows
      ? _windowsAccelerator
      : _cAccelerator;
  try {
    final written = accelerator.encrypt(
      Uint8List(32),
      Uint8List(16),
      Uint8List(0),
      0,
      0,
      Uint8List(16),
      0,
    );
    if (written != 16) return;
  } catch (_) {
    return;
  }
  _installAccelerator(installAes256CbcAccelerator, accelerator);
}

// Hive CE 2.27 only accepts the AES accelerator.
void _installAccelerator(
  void Function(Aes256CbcAccelerator) install,
  Aes256CbcAccelerator accelerator,
) {
  if (install is _InstallWithRandom) {
    install(accelerator, fillRandomBytes: _nativeRandom());
  } else {
    install(accelerator);
  }
}

typedef _InstallWithRandom =
    void Function(
      Aes256CbcAccelerator, {
      void Function(Uint8List)? fillRandomBytes,
    });

void Function(Uint8List)? _nativeRandom() {
  final fill = Platform.isMacOS || Platform.isIOS
      ? _fillRandomApple
      : Platform.isWindows
      ? _fillRandomWindows
      : _fillRandomC;
  try {
    final probe = Uint8List(32);
    fill(probe);
    var nonZero = 0;
    for (var i = 0; i < probe.length; i++) {
      nonZero |= probe[i];
    }
    if (nonZero == 0) return null;
  } catch (_) {
    return null;
  }
  return fill;
}
