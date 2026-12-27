import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/hive.dart';

@Native<
  Int32 Function(
    Uint32 op,
    Uint32 alg,
    Uint32 options,
    Pointer<Uint8> key,
    Size keyLength,
    Pointer<Uint8> iv,
    Pointer<Uint8> dataIn,
    Size dataInLength,
    Pointer<Uint8> dataOut,
    Size dataOutAvailable,
    Pointer<Uint64> dataOutMoved,
  )
>(symbol: 'CCCrypt', isLeaf: true)
external int _ccCrypt(
  int op,
  int alg,
  int options,
  Pointer<Uint8> key,
  int keyLength,
  Pointer<Uint8> iv,
  Pointer<Uint8> dataIn,
  int dataInLength,
  Pointer<Uint8> dataOut,
  int dataOutAvailable,
  Pointer<Uint64> dataOutMoved,
);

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

final _outLen = Uint64List(1);

Uint8List _inputView(Uint8List bytes, int offset, int length) {
  if (offset == 0 && length == bytes.length) return bytes;
  return Uint8List.sublistView(bytes, offset, offset + length);
}

int _computeApple(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff, {
  required bool encrypt,
}) {
  if (!encrypt && (inpLength < 16 || (inpLength & 15) != 0)) {
    throw ArgumentError('Invalid or corrupted pad block');
  }

  final status = _ccCrypt(
    encrypt ? 0 : 1, // kCCEncrypt / kCCDecrypt
    0, // kCCAlgorithmAES
    // CommonCrypto does not reliably reject invalid PKCS7 padding on decrypt;
    // decrypt raw CBC blocks and validate/strip PKCS7 padding explicitly.
    encrypt ? 1 : 0, // kCCOptionPKCS7Padding on encrypt, raw CBC on decrypt
    key.address,
    32,
    iv.address,
    _inputView(inp, inpOff, inpLength).address,
    inpLength,
    (outOff == 0 ? out : Uint8List.sublistView(out, outOff)).address,
    out.length - outOff,
    _outLen.address,
  );
  if (status != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  final written = _outLen[0];
  if (encrypt) return written;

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
  final status = _hiveAes256CbcCrypt(
    encrypt ? 1 : 0,
    key.address,
    iv.address,
    _inputView(inp, inpOff, inpLength).address,
    inpLength,
    (outOff == 0 ? out : Uint8List.sublistView(out, outOff)).address,
    out.length - outOff,
    _outLen.address,
  );
  if (status != 0) {
    throw ArgumentError('Invalid or corrupted pad block');
  }
  return _outLen[0];
}

int _encryptApple(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) => _computeApple(key, iv, inp, inpOff, inpLength, out, outOff, encrypt: true);

int _decryptApple(
  Uint8List key,
  Uint8List iv,
  Uint8List inp,
  int inpOff,
  int inpLength,
  Uint8List out,
  int outOff,
) =>
    _computeApple(key, iv, inp, inpOff, inpLength, out, outOff, encrypt: false);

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
  } on ArgumentError {
    return;
  }
  installAes256CbcAccelerator(accelerator);
}
