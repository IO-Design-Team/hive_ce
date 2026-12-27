import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/src/crypto/aes_cbc_pkcs7.dart';
import 'package:hive_ce/src/crypto/crc32.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('initFlutter computes checksums with zlib', (tester) async {
    await Hive.initFlutter();
    final nativeCompute = Crc32.nativeCompute;
    addTearDown(() => Crc32.nativeCompute = nativeCompute);

    final bytes = Uint8List.fromList(List.generate(1000, (i) => i));
    Crc32.nativeCompute = null;
    expect(
      nativeCompute?.call(bytes, 0, 0, bytes.length),
      Crc32.compute(bytes),
    );
    expect(
      nativeCompute?.call(bytes, 0x1234abcd, 17, 500),
      Crc32.compute(bytes, crc: 0x1234abcd, offset: 17, length: 500),
    );
  }, skip: kIsWeb);

  testWidgets('IsolatedHive.initFlutter uses zlib checksums', (tester) async {
    await IsolatedHive.initFlutter();
    addTearDown(() async {
      await IsolatedHive.deleteBoxFromDisk('zlib_test');
      await IsolatedHive.close();
    });

    final box = await IsolatedHive.openBox<Uint8List>('zlib_test');
    final payload = Uint8List.fromList(List.generate(4096, (i) => i));
    await box.put('key', payload);
    await box.close();

    final reopened = await IsolatedHive.openBox<Uint8List>('zlib_test');
    expect(await reopened.get('key'), payload);
  }, skip: kIsWeb);

  testWidgets('initFlutter accelerates AES-256-CBC natively', (tester) async {
    await Hive.initFlutter();
    final nativeCrypt = AesCbcPkcs7.nativeCrypt;
    addTearDown(() => AesCbcPkcs7.nativeCrypt = nativeCrypt);
    if (nativeCrypt == null) {
      fail('Expected initFlutter to install native AES-256-CBC');
    }

    final key = Uint8List.fromList(List.generate(32, (i) => i));
    final iv = Uint8List.fromList(List.generate(16, (i) => i + 32));
    final dartCipher = AesCbcPkcs7(key);
    AesCbcPkcs7.nativeCrypt = null;

    for (final len in [0, 1, 15, 16, 17, 256, 1000]) {
      final inp = Uint8List.fromList(List.generate(len + 8, (i) => i & 0xff));
      final nativeEnc = Uint8List(len + 32);
      final dartEnc = Uint8List(len + 32);
      final nEncLen = nativeCrypt(
        key,
        iv,
        inp,
        5,
        len,
        nativeEnc,
        3,
        encrypt: true,
      );
      final dEncLen = dartCipher.encrypt(iv, inp, 5, len, dartEnc, 3);
      expect(nEncLen, dEncLen);
      expect(nativeEnc, dartEnc);

      final nativeDec = Uint8List(len + 32);
      final nDecLen = nativeCrypt(
        key,
        iv,
        nativeEnc,
        3,
        nEncLen,
        nativeDec,
        7,
        encrypt: false,
      );
      expect(nDecLen, len);
      expect(
        Uint8List.sublistView(nativeDec, 7, 7 + nDecLen),
        Uint8List.sublistView(inp, 5, 5 + len),
      );
    }

    final badOut = Uint8List(32);
    expect(
      () => nativeCrypt(key, iv, Uint8List(0), 0, 0, badOut, 0, encrypt: false),
      throwsArgumentError,
    );
    expect(
      () =>
          nativeCrypt(key, iv, Uint8List(15), 0, 15, badOut, 0, encrypt: false),
      throwsArgumentError,
    );
    expect(
      () =>
          nativeCrypt(key, iv, Uint8List(16), 0, 16, badOut, 0, encrypt: false),
      throwsArgumentError,
    );
    expect(
      () => nativeCrypt(key, iv, Uint8List(5), 0, 6, badOut, 0, encrypt: true),
      throwsRangeError,
    );
    expect(
      () => nativeCrypt(
        key,
        iv,
        Uint8List(5),
        0,
        5,
        Uint8List(15),
        0,
        encrypt: true,
      ),
      throwsArgumentError,
    );
    // Change a padding byte while keeping the final length byte intact.
    final validEnc = Uint8List(16);
    nativeCrypt(
      key,
      iv,
      Uint8List.fromList([1, 2, 3, 4, 5]),
      0,
      5,
      validEnc,
      0,
      encrypt: true,
    );
    expect(
      () => nativeCrypt(
        key,
        iv,
        validEnc,
        0,
        16,
        Uint8List(4),
        0,
        encrypt: false,
      ),
      throwsArgumentError,
    );
    final multiEnc = Uint8List(32);
    nativeCrypt(key, iv, Uint8List(20), 0, 20, multiEnc, 0, encrypt: true);
    expect(
      () => nativeCrypt(
        key,
        iv,
        multiEnc,
        0,
        32,
        Uint8List(15),
        0,
        encrypt: false,
      ),
      throwsArgumentError,
    );
    final corruptedIv = Uint8List.fromList(iv)..[14] ^= 1;
    expect(
      () => nativeCrypt(
        key,
        corruptedIv,
        validEnc,
        0,
        16,
        badOut,
        0,
        encrypt: false,
      ),
      throwsArgumentError,
    );
  }, skip: kIsWeb);

  testWidgets('IsolatedHive.initFlutter uses native AES-256-CBC', (
    tester,
  ) async {
    await IsolatedHive.initFlutter();
    expect(AesCbcPkcs7.nativeCrypt, isNotNull);
    addTearDown(() async {
      await IsolatedHive.deleteBoxFromDisk('aes_test');
      await IsolatedHive.close();
    });

    final cipher = HiveAesCipher(List.generate(32, (i) => i));
    final box = await IsolatedHive.openBox<Uint8List>(
      'aes_test',
      encryptionCipher: cipher,
    );
    final payload = Uint8List.fromList(List.generate(4096, (i) => i & 0xff));
    await box.put('key', payload);
    await box.close();

    final reopened = await IsolatedHive.openBox<Uint8List>(
      'aes_test',
      encryptionCipher: cipher,
    );
    expect(await reopened.get('key'), payload);
  }, skip: kIsWeb);
}
