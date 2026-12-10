import 'dart:convert';
import 'dart:io';

import 'package:hive/hive.dart';
import 'package:isar/isar.dart';
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

const _name = 'test_box';

var _initialized = false;

Future<void> initHive() async {
  if (_initialized) return;
  _initialized = true;
  final dylib = [
    'assets/libisar_macos.dylib',
    '../hive_v4/assets/libisar_macos.dylib',
  ].firstWhere((path) => File(path).existsSync());
  await Isar.initialize(dylib);
  Hive.defaultDirectory = '.';
  Hive.registerAdapter(
    'TestModel',
    (json) => TestModel.fromJson((json as Map).cast<String, Object?>()),
  );
}

/// `put` and `putAll` commit to disk before they return, so there is no flush.
final hive = Target.create(
  name: 'Hive v4',
  initialize: initHive,
  closeEngine: Hive.closeAllBoxes,
  // Hive v4 stores JSON values. Encode bytes as a base64 string.
  openLarge: largeDatabase(
    open: (path) =>
        Hive.box<String>(name: _name, directory: path, maxSizeMiB: 1024),
    addAll: (box, values) => box.addAll(values.map(base64Encode).toList()),
    readAll: (box) => box.getRange(0, box.length).map(base64Decode).toList(),
    close: (box) => box.close(),
  ),
  open: (directory, {disableAutoCompaction = false}) =>
      Hive.box<TestModel>(name: _name, directory: directory, maxSizeMiB: 1024),
  openEncrypted: (directory) => Hive.box<TestModel>(
    name: _name,
    directory: directory,
    encryptionKey: encryptionKeyString,
    maxSizeMiB: 1024,
  ),
  put: (box, value) => box.put(value.id, value),
  putAll: (box, values) => box.putAll(testModelMap(values)),
  get: (box, key) => box.get(key),
  readAll: (box) => box.getRange(0, box.length),
  close: (box) => box.close(),
);
