import 'dart:async';
import 'dart:typed_data';

import 'package:hive/hive.dart';
import 'package:hive_v2_storage_benchmark/test_model_adapter.dart';
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

const _name = 'test_box';

void initHive() {
  Hive.init('.');
  if (!Hive.isAdapterRegistered(0)) {
    Hive.registerAdapter(TestModelAdapter());
  }
}

final hive = _boxTarget(
  'Hive v2',
  open: (directory, {disableAutoCompaction = false}) => disableAutoCompaction
      ? Hive.openBox<TestModel>(
          _name,
          path: directory,
          compactionStrategy: (_, _) => false,
        )
      : Hive.openBox<TestModel>(_name, path: directory),
  openEncrypted: (directory) => Hive.openBox<TestModel>(
    _name,
    path: directory,
    encryptionCipher: HiveAesCipher(encryptionKeyBytes),
  ),
  openLarge: _largeBox(
    (path) => Hive.openBox<Uint8List>(_name, path: path),
    (box) => box.values.toList(),
  ),
  get: (box, key) => box.get(key),
  readAll: (box) => box.values.toList(),
);

final hiveLazy = _boxTarget(
  'Hive v2 (lazy)',
  open: (directory, {disableAutoCompaction = false}) => disableAutoCompaction
      ? Hive.openLazyBox<TestModel>(
          _name,
          path: directory,
          compactionStrategy: (_, _) => false,
        )
      : Hive.openLazyBox<TestModel>(_name, path: directory),
  openEncrypted: (directory) => Hive.openLazyBox<TestModel>(
    _name,
    path: directory,
    encryptionCipher: HiveAesCipher(encryptionKeyBytes),
  ),
  openLarge: _largeBox(
    (path) => Hive.openLazyBox<Uint8List>(_name, path: path),
    (box) => _readLazy(box.keys, box.get),
  ),
  get: (box, key) => box.get(key),
  readKeys: (box) => box.keys.toList(),
  readAll: (box) => _readLazy(box.keys, box.get),
);

Future<List<T>> _readLazy<T>(
  Iterable<dynamic> keys,
  Future<T?> Function(dynamic key) get,
) async => [for (final key in keys) ?await get(key)];

Target _boxTarget<T extends BoxBase<TestModel>>(
  String name, {
  required Future<T> Function(String directory, {bool disableAutoCompaction})
  open,
  required Future<T> Function(String directory) openEncrypted,
  required OpenLargeDatabase openLarge,
  required FutureOr<TestModel?> Function(T box, String key) get,
  required FutureOr<List<Object?>> Function(T box) readAll,
  FutureOr<List<Object?>> Function(T box)? readKeys,
}) => Target.create(
  name: name,
  initialize: initHive,
  closeEngine: Hive.close,
  openLarge: openLarge,
  open: open,
  openEncrypted: openEncrypted,
  put: (box, value) => box.put(value.id, value),
  putAll: (box, values) => box.putAll(testModelMap(values)),
  flush: (box) => box.flush(),
  get: get,
  readAll: readAll,
  readKeys: readKeys,
  deleteAll: (box, keys) => box.deleteAll(keys),
  compact: (box) => box.compact(),
  close: (box) => box.close(),
);

OpenLargeDatabase _largeBox<T extends BoxBase<Uint8List>>(
  Future<T> Function(String path) open,
  FutureOr<List<Uint8List>> Function(T box) readAll,
) => largeDatabase(
  open: open,
  addAll: (box, values) => box.addAll(values),
  flush: (box) => box.flush(),
  readAll: readAll,
  close: (box) => box.close(),
);
