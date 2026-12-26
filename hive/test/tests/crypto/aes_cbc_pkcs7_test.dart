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

      final calls = <({int inpOff, int inpLength, int outOff, bool encrypt})>[];
      installAes256CbcAccelerator((
        keyBytes,
        ivBytes,
        inp,
        inpOff,
        inpLength,
        out,
        outOff, {
        required encrypt,
      }) {
        expect(keyBytes, key);
        expect(ivBytes.length, 16);
        calls.add(
          (
            inpOff: inpOff,
            inpLength: inpLength,
            outOff: outOff,
            encrypt: encrypt,
          ),
        );
        for (var i = 0; i < inpLength; i++) {
          out[outOff + i] = inp[inpOff + i] ^ 0x5a;
        }
        return inpLength;
      });

      final aes = AesCbcPkcs7(key);
      final plain = Uint8List.fromList([0, 0, 10, 20, 30, 40]);
      final encOut = Uint8List(32);
      final encLen = aes.encrypt(iv, plain, 2, 4, encOut, 3);
      expect(encLen, 4);

      final decOut = Uint8List(32);
      final decLen = aes.decrypt(iv, encOut, 3, encLen, decOut, 5);
      expect(decLen, 4);
      expect(decOut.view(5, 4), [10, 20, 30, 40]);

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
        (inpOff: 2, inpLength: 4, outOff: 3, encrypt: true),
        (inpOff: 3, inpLength: 4, outOff: 5, encrypt: false),
        (inpOff: 2, inpLength: 4, outOff: 20, encrypt: true),
        (inpOff: 20, inpLength: 4, outOff: 6, encrypt: false),
      ]);
    });
  });
}
