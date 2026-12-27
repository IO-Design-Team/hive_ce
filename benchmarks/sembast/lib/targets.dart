import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:pointycastle/export.dart';
import 'package:sembast/blob.dart';
import 'package:sembast/sembast_io.dart';
// sembast has no public way to wait for pending writes
// ignore: implementation_imports
import 'package:sembast/src/database_impl.dart';
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

final _store = stringMapStoreFactory.store();
final _largeStore = StoreRef<int, Blob>('large_values');
final _encryptedCodec = SembastCodec(
  signature: 'aes256cbc',
  codec: _AesSembastCodec(Uint8List.fromList(encryptionKeyBytes)),
);

final sembast = Target.create(
  name: 'sembast',
  openLarge: largeDatabase(
    open: (path) => databaseFactoryIo.openDatabase('$path/values.db'),
    addAll: (db, values) =>
        _largeStore.addAll(db, values.map(Blob.new).toList()),
    flush: _flush,
    readAll: (db) async => [
      for (final record in await _largeStore.find(db)) record.value.bytes,
    ],
    close: (db) => db.close(),
  ),
  open: (directory, {disableAutoCompaction = false}) =>
      databaseFactoryIo.openDatabase('$directory/test_box.db'),
  openEncrypted: (directory) => databaseFactoryIo.openDatabase(
    '$directory/test_box.db',
    codec: _encryptedCodec,
  ),
  put: (db, value) => _store.record(value.id).put(db, value.toJson()),
  putAll: (db, values) => _store
      .records([for (final value in values) value.id])
      .put(db, [for (final value in values) value.toJson()]),
  flush: _flush,
  get: (db, key) async {
    final json = await _store.record(key).get(db);
    return json == null ? null : TestModel.fromJson(json);
  },
  readAll: (db) async => [
    for (final record in await _store.find(db))
      TestModel.fromJson(record.value),
  ],
  deleteAll: (db, keys) => _store.records(keys).delete(db),
  compact: (db) async {
    await db.compact();
    await _flush(db);
  },
  close: (db) => db.close(),
);

Future<void> _flush(Database db) async {
  // Writes return before sembast appends the records to its file.
  await (db as SembastDatabase).flush();
  final file = await File(db.path).open(mode: FileMode.append);
  try {
    await file.flush();
  } finally {
    await file.close();
  }
}

@immutable
class _AesSembastCodec extends Codec<Object?, String> {
  @override
  final Converter<Object?, String> encoder;

  @override
  final Converter<String, Object?> decoder;

  _AesSembastCodec(Uint8List key)
    : encoder = _AesSembastEncoder(KeyParameter(key)),
      decoder = _AesSembastDecoder(KeyParameter(key));
}

@immutable
class _AesSembastEncoder extends Converter<Object?, String> {
  static final _ivRandom = Random.secure();
  final PaddedBlockCipherImpl _cipher;

  _AesSembastEncoder(KeyParameter key)
    : _cipher = _createAesCbcCipher(key, forEncryption: true);

  @override
  String convert(Object? input) {
    final iv = Uint8List(16);
    final words = iv.buffer.asUint32List();
    for (var i = 0; i < words.length; i++) {
      words[i] = _ivRandom.nextInt(0x100000000);
    }

    final encrypted = _processAesCbc(
      _cipher,
      iv,
      utf8.encode(jsonEncode(input)),
      encrypt: true,
    );
    final output = Uint8List(iv.length + encrypted.length)
      ..setRange(0, iv.length, iv)
      ..setRange(iv.length, iv.length + encrypted.length, encrypted);
    return base64Encode(output);
  }
}

@immutable
class _AesSembastDecoder extends Converter<String, Object?> {
  final PaddedBlockCipherImpl _cipher;

  _AesSembastDecoder(KeyParameter key)
    : _cipher = _createAesCbcCipher(key, forEncryption: false);

  @override
  Object? convert(String input) {
    final bytes = base64Decode(input);
    final iv = Uint8List.sublistView(bytes, 0, 16);
    final ciphertext = Uint8List.sublistView(bytes, 16);
    final decrypted = _processAesCbc(_cipher, iv, ciphertext, encrypt: false);
    return jsonDecode(utf8.decode(decrypted));
  }
}

PaddedBlockCipherImpl _createAesCbcCipher(
  KeyParameter key, {
  required bool forEncryption,
}) => PaddedBlockCipherImpl(
  PKCS7Padding(),
  CBCBlockCipher(
    _CachedKeyBlockCipher(
      AESEngine(),
      forEncryption: forEncryption,
      params: key,
    ),
  ),
);

Uint8List _processAesCbc(
  PaddedBlockCipherImpl cipher,
  Uint8List iv,
  Uint8List input, {
  required bool encrypt,
}) {
  cipher.init(
    encrypt,
    PaddedBlockCipherParameters<ParametersWithIV<Null>, Null>(
      ParametersWithIV<Null>(null, iv),
      null,
    ),
  );
  return cipher.process(input);
}

class _CachedKeyBlockCipher implements BlockCipher {
  final BlockCipher _cipher;
  final bool _forEncryption;

  _CachedKeyBlockCipher(
    this._cipher, {
    required bool forEncryption,
    required CipherParameters params,
  }) : _forEncryption = forEncryption {
    _cipher.init(forEncryption, params);
  }

  @override
  String get algorithmName => _cipher.algorithmName;

  @override
  int get blockSize => _cipher.blockSize;

  @override
  void init(bool forEncryption, CipherParameters? params) {
    assert(forEncryption == _forEncryption);
  }

  @override
  Uint8List process(Uint8List data) => _cipher.process(data);

  @override
  int processBlock(Uint8List inp, int inpOff, Uint8List out, int outOff) =>
      _cipher.processBlock(inp, inpOff, out, outOff);

  @override
  void reset() => _cipher.reset();
}
