import 'dart:io';

import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/report.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

const workerEnvironment = 'HIVE_BENCH_WORKER';
const _resultPrefix = 'BENCH ';

/// Measures peak RSS and database size. Each sample starts a fresh process
/// because a process's peak RSS never decreases.
Future<List<BenchmarkResult>> runMemoryBenchmarks(List<Target> targets) async {
  final results = <BenchmarkResult>[];
  for (final (index, target) in targets.indexed) {
    stdout.write('${target.name} · Memory and size … ');
    final dir = await Directory.current.createTemp('memory_fixture_');
    try {
      final samples = await collectSamples(() => _measure(index, dir));
      final write = averageSamples(samples.map((sample) => sample.write));
      final open = averageSamples(samples.map((sample) => sample.open));
      final read = averageSamples(samples.map((sample) => sample.read));
      final size = averageSamples(samples.map((sample) => sample.size));

      results.addAll([
        BenchmarkResult(Scenario.writePeak, target.name, value: write),
        BenchmarkResult(Scenario.openPeak, target.name, value: open),
        BenchmarkResult(Scenario.readPeak, target.name, value: read),
        BenchmarkResult(Scenario.databaseSize, target.name, value: size),
      ]);
      stdout.writeln(
        '${Scenario.writePeak.format(write)} MiB write, '
        '${Scenario.openPeak.format(open)} MiB open, '
        '${Scenario.readPeak.format(read)} MiB read, '
        '${Scenario.databaseSize.format(size)} MiB on disk',
      );
    } finally {
      deleteDatabase(dir.path);
    }
  }
  return results;
}

/// Measures peak RSS while opening a prepared compaction fixture and compacting.
Future<int> measureCompactionMemory(int index, Directory templateDir) async {
  final samples = await collectSamples(() async {
    final runDir = await Directory.current.createTemp('compaction_mem_');
    try {
      copyDirectory(templateDir, runDir);
      final [peak] = await _runWorker('compact|$index|${runDir.path}');
      return peak;
    } finally {
      deleteDatabase(runDir.path);
    }
  });
  return averageSamples(samples);
}

Future<({int write, int open, int read, int size})> _measure(
  int index,
  Directory dir,
) async {
  final [write] = await _runWorker('write|$index|${dir.path}');
  final size = databaseSize(dir.path);
  final [open, read] = await _runWorker('open|$index|${dir.path}');
  return (write: write, open: open, read: read, size: size);
}

Future<void> runMemoryWorker(List<Target> targets, String spec) async {
  final parts = spec.split('|');
  if (parts.length != 3) {
    throw ArgumentError('Invalid memory worker spec: $spec');
  }
  final [scenario, indexStr, directory] = parts;
  final target = targets[int.parse(indexStr)];
  final baseline = ProcessInfo.currentRss;
  await target.initialize?.call();

  try {
    switch (scenario) {
      case 'write':
        final values = testModels(recordCount);
        deleteDatabase(directory);
        Directory(directory).createSync(recursive: true);
        await withDatabase(
          () => target.open(directory),
          (db) => db.writeBatch(values),
        );
        stdout.writeln('$_resultPrefix${ProcessInfo.maxRss - baseline}');
      case 'open':
        final [open, read] = await withDatabase(() => target.open(directory), (
          db,
        ) async {
          final open = ProcessInfo.maxRss - baseline;
          final values = await db.readAll();
          final read = ProcessInfo.maxRss - baseline;
          checkCount(values, recordCount);
          return [open, read];
        });
        stdout.writeln('$_resultPrefix$open $read');
      case 'compact':
        await withDatabase(
          () => target.open(directory, disableAutoCompaction: true),
          (db) => db.compact?.call(),
        );
        stdout.writeln('$_resultPrefix${ProcessInfo.maxRss - baseline}');
      default:
        throw ArgumentError('Unknown memory benchmark: $scenario');
    }
  } finally {
    await target.close?.call();
  }
  await stdout.flush();
}

Future<List<int>> _runWorker(String spec) async {
  final result = await Process.run(
    Platform.resolvedExecutable,
    const [],
    environment: {workerEnvironment: spec},
  );
  final measurements = (result.stdout as String)
      .split('\n')
      .where((line) => line.startsWith(_resultPrefix));
  if (result.exitCode != 0 || measurements.isEmpty) {
    throw StateError(
      'Memory measurement $spec failed:\n${result.stdout}${result.stderr}',
    );
  }
  return measurements.last
      .substring(_resultPrefix.length)
      .split(' ')
      .map(int.parse)
      .toList();
}
