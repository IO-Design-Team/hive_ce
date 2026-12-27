import 'dart:typed_data';

import 'package:hive_ce/hive.dart';
import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/util/extensions.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

import 'message.dart';

PaddedBlockCipherImpl getCipher() {
  final pcCipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  pcCipher.init(
    true,
    PaddedBlockCipherParameters(
      ParametersWithIV(KeyParameter(key), iv),
      null,
    ),
  );
  return pcCipher;
}

void main() {
  group('AesCbcPkcs7', () {
    test('.encrypt()', () {
      final out = Uint8List(1100);
      final cipher = AesCbcPkcs7(key);
      for (var i = 1; i < 1000; i++) {
        final input = message.view(0, i);
        final outLen = cipher.encrypt(iv, input, 0, i, out, 0);
        final pcOut = getCipher().process(input);

        expect(out.view(0, outLen), pcOut);
      }
    });

    test('.decrypt()', () {
      final out = Uint8List(1100);
      final cipher = AesCbcPkcs7(key);
      for (var i = 1; i < 1000; i++) {
        final input = message.view(0, i);
        final encrypted = getCipher().process(input);
        final outLen =
            cipher.decrypt(iv, encrypted, 0, encrypted.length, out, 0);
        expect(out.view(0, outLen), input);
      }
    });

    test('uses the installed accelerator and forwards offsets', () {
      final previous = AesCbcPkcs7.nativeCrypt;
      addTearDown(() => AesCbcPkcs7.nativeCrypt = previous);

      final calls = <(int, int, int, bool)>[];
      int recordCall(
        Uint8List keyBytes,
        Uint8List ivBytes,
        Uint8List inp,
        int inpOff,
        int inpLength,
        Uint8List out,
        int outOff,
        bool encrypt,
      ) {
        expect(keyBytes, key);
        expect(ivBytes.length, 16);
        calls.add((inpOff, inpLength, outOff, encrypt));
        out.setRange(outOff, outOff + inpLength, inp, inpOff);
        return inpLength;
      }

      installAes256CbcAccelerator(
        Aes256CbcAccelerator(
          encrypt: (k, iv, inp, inpOff, inpLength, out, outOff) =>
              recordCall(k, iv, inp, inpOff, inpLength, out, outOff, true),
          decrypt: (k, iv, inp, inpOff, inpLength, out, outOff) =>
              recordCall(k, iv, inp, inpOff, inpLength, out, outOff, false),
        ),
      );

      final plain = Uint8List.fromList([0, 0, 10, 20, 30, 40]);
      final hiveCipher = HiveAesCipher(key);
      final cipherOut = Uint8List(48);
      final cipherEncLen = hiveCipher.encrypt(plain, 2, 4, cipherOut, 4);
      expect(cipherEncLen, 20);

      final cipherDecOut = Uint8List(48);
      final cipherDecLen =
          hiveCipher.decrypt(cipherOut, 4, cipherEncLen, cipherDecOut, 6);
      expect(cipherDecLen, 4);
      expect(cipherDecOut.view(6, 4), [10, 20, 30, 40]);

      expect(calls, [
        (2, 4, 20, true),
        (20, 4, 6, false),
      ]);
    });

    test('HiveAesCipher respects non-zero offsets without native accelerator',
        () {
      final previous = AesCbcPkcs7.nativeCrypt;
      addTearDown(() => AesCbcPkcs7.nativeCrypt = previous);
      AesCbcPkcs7.nativeCrypt = null;

      final plain = Uint8List.fromList([99, 98, 10, 20, 30, 40, 97]);
      final hiveCipher = HiveAesCipher(key);
      final cipherOut = Uint8List(64);
      final encLen = hiveCipher.encrypt(plain, 2, 4, cipherOut, 4);
      expect(encLen, 32);
      expect(cipherOut.view(0, 4), [0, 0, 0, 0]);

      final decOut = Uint8List(64);
      final decLen = hiveCipher.decrypt(cipherOut, 4, encLen, decOut, 6);
      expect(decLen, 4);
      expect(decOut.view(0, 6), [0, 0, 0, 0, 0, 0]);
      expect(decOut.view(6, 4), [10, 20, 30, 40]);
    });
  });
}
