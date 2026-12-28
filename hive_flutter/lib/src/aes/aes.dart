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

// --- Bundled C implementation ---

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

// --- Shared scratch buffers and helpers ---

final _outLen = Uint64List(1);
final _handleOut = Uint64List(1);
final _lastBlock = Uint8List(16);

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

// The system library works without a C compiler. Only cache handles when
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
    _ccRelease(handle);
  }
}

_NativeKey _getKey(Uint8List key, Uint8List iv, {required bool encrypt}) {
  _checkKeyAndIv(key, iv);
  final keys = encrypt ? _encryptionKeys : _decryptionKeys;
  final cached = keys[key];
  if (cached != null && _keyEquals(key, cached.bytes)) return cached;
  final finalizer = _keyFinalizer;
  final status = _ccCreate(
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
    if (status != 0) {
      throw ArgumentError('Invalid or corrupted pad block');
    }
    return _stripPkcs7Padding(out, outOff, _outLen[0]);
  } finally {
    entry.releaseIfUncached();
  }
}

// --- Bundled C implementation ---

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

const _appleAccelerator = Aes256CbcAccelerator(
  encrypt: _encryptApple,
  decrypt: _decryptApple,
);

const _cAccelerator = Aes256CbcAccelerator(
  encrypt: _encryptC,
  decrypt: _decryptC,
);

/// Computes Hive AES-256-CBC encryption/decryption natively if available
void useNativeAes256Cbc() {
  final accelerator = Platform.isMacOS || Platform.isIOS
      ? _appleAccelerator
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
  installAes256CbcAccelerator(accelerator);
}
