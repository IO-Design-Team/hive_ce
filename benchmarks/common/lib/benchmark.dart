import 'dart:async';
import 'dart:io';

import 'package:storage_benchmark/target.dart';

const recordCount = 10000;
const individualWriteCount = 1000;
const randomReadCount = 1000;
const compactionRecordCount = 25000;
const compactionDeletedCount = 22500;
const compactionLiveCount = compactionRecordCount - compactionDeletedCount;
const largeValueCount = 32;
const largeValueBytes = 1024 * 1024;
const benchmarkRuns = 3;

const timeLimit = Duration(minutes: 1);

const encryptionKeyBytes = [
  1,
  2,
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
  17,
  18,
  19,
  20,
  21,
  22,
  23,
  24,
  25,
  26,
  27,
  28,
  29,
  30,
  31,
  32,
];
const encryptionKeyHex =
    '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';
const encryptionKeyString = '0102030405060708090a0b0c0d0e0f10';

/// Measures sequentially so samples never compete for resources.
Future<List<T>> collectSamples<T>(Future<T> Function() measure) async => [
  for (var run = 0; run < benchmarkRuns; run++) await measure(),
];

int averageSamples(Iterable<int> samples) =>
    (samples.reduce((sum, sample) => sum + sample) / samples.length).round();

/// Thrown by workloads that can stop partway through a timed operation.
class TimeLimitExceeded implements Exception {}

/// Keeps teardown outside the timed operations and closes a database on failure.
Future<T> withDatabase<D extends BenchmarkDatabase<Object?, Object?>, T>(
  Future<D> Function() open,
  FutureOr<T> Function(D database) action,
) async {
  final db = await open();
  try {
    return await action(db);
  } finally {
    await db.close();
  }
}

void deleteDatabase(String path) {
  final type = FileSystemEntity.typeSync(path);
  if (type == FileSystemEntityType.directory) {
    Directory(path).deleteSync(recursive: true);
  } else if (type != FileSystemEntityType.notFound) {
    File(path).deleteSync();
  }
}

/// Recursively copies [source] into [destination].
void copyDirectory(Directory source, Directory destination) {
  destination.createSync(recursive: true);
  for (final entity in source.listSync(followLinks: false)) {
    final name = entity.uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .last;
    final targetPath = '${destination.path}${Platform.pathSeparator}$name';
    if (entity is Directory) {
      copyDirectory(entity, Directory(targetPath));
    } else if (entity is File) {
      entity.copySync(targetPath);
    }
  }
}

/// Bytes on disk for a database file, or every file in a database directory.
int databaseSize(String path) {
  if (FileSystemEntity.isDirectorySync(path)) {
    return Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .fold(0, (size, file) => size + file.lengthSync());
  }
  return File(path).lengthSync();
}

void checkCount(List<Object?> values, int count) {
  if (values.length != count) {
    throw StateError('Read ${values.length} values, expected $count');
  }
}
