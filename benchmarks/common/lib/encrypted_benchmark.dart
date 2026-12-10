import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/report.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

/// Times AES-256 encrypted batch writes and reopening for a read.
Future<List<BenchmarkResult>> runEncryptedBenchmarks(
  List<Target> targets,
) async {
  final results = <BenchmarkResult>[];
  final values = testModels(recordCount);

  for (final target in targets) {
    final openEncrypted = target.openEncrypted;
    if (openEncrypted == null) continue;

    await target.initialize?.call();
    final fixtureDir = await Directory.current.createTemp('encrypted_fixture_');
    try {
      stdout.write('${target.name} · ${Scenario.encryptedBatchWrite.label} … ');
      final writeTime = await _averageTime(
        () => _measureBatchWrite(openEncrypted, fixtureDir, values),
      );
      final writeResult = BenchmarkResult(
        Scenario.encryptedBatchWrite,
        target.name,
        value: writeTime,
      );
      results.add(writeResult);
      stdout.writeln(
        writeTime == null
            ? writeResult.displayValue
            : '${writeResult.displayValue} ms',
      );
      if (writeTime != null) {
        _verifyEncrypted(fixtureDir, values.first.email);
      }

      stdout.write(
        '${target.name} · ${Scenario.encryptedOpenAndRead.label} … ',
      );
      final readTime = writeTime == null
          ? null
          : await _averageTime(
              () => _measureOpenAndRead(openEncrypted, fixtureDir),
            );
      final readResult = BenchmarkResult(
        Scenario.encryptedOpenAndRead,
        target.name,
        value: readTime,
      );
      results.add(readResult);
      stdout.writeln(
        readTime == null
            ? readResult.displayValue
            : '${readResult.displayValue} ms',
      );
    } finally {
      deleteDatabase(fixtureDir.path);
      await target.close?.call();
    }
  }
  return results;
}

Future<int?> _averageTime(Future<int> Function() measure) async {
  try {
    return averageSamples(await collectSamples(measure));
  } on TimeLimitExceeded {
    return null;
  }
}

Future<int> _measureBatchWrite(
  Future<RecordDatabase> Function(String directory) openEncrypted,
  Directory fixtureDir,
  List<TestModel> values,
) {
  deleteDatabase(fixtureDir.path);
  fixtureDir.createSync(recursive: true);
  return withDatabase(() => openEncrypted(fixtureDir.path), (db) async {
    final stopwatch = Stopwatch()..start();
    await db.writeBatch(values);
    stopwatch.stop();
    if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
    return stopwatch.elapsedMicroseconds;
  });
}

Future<int> _measureOpenAndRead(
  Future<RecordDatabase> Function(String directory) openEncrypted,
  Directory fixtureDir,
) {
  final stopwatch = Stopwatch()..start();
  return withDatabase(() => openEncrypted(fixtureDir.path), (db) async {
    checkCount(await db.readAfterOpen(), recordCount);
    stopwatch.stop();
    if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
    return stopwatch.elapsedMicroseconds;
  });
}

void _verifyEncrypted(Directory fixtureDir, String secretSample) {
  final files = fixtureDir.listSync(recursive: true).whereType<File>().toList();
  if (files.isEmpty || files.every((file) => file.lengthSync() == 0)) {
    throw StateError(
      'No encrypted database files written in ${fixtureDir.path}',
    );
  }

  final markers = [utf8.encode(secretSample), ascii.encode('SQLite format 3')];
  for (final file in files) {
    final bytes = file.readAsBytesSync();
    for (final marker in markers) {
      if (_containsBytes(bytes, marker)) {
        throw StateError('Plaintext data found in ${file.path}');
      }
    }
  }
}

bool _containsBytes(Uint8List haystack, List<int> needle) {
  if (needle.isEmpty || haystack.length < needle.length) return false;
  final limit = haystack.length - needle.length;
  for (var i = 0; i <= limit; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}
