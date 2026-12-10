import 'dart:io';

import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/memory_benchmark.dart';
import 'package:storage_benchmark/report.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

/// Times explicit database compaction and measures peak compaction RSS.
Future<List<BenchmarkResult>> runCompactionBenchmarks(
  List<Target> targets,
) async {
  final results = <BenchmarkResult>[];
  final values = testModels(compactionRecordCount);
  final deletedKeys = [
    for (var i = 0; i < compactionDeletedCount; i++) values[i].id,
  ];

  for (final (index, target) in targets.indexed) {
    if (!target.supportsCompaction) continue;

    await target.initialize?.call();
    final templateDir = await Directory.current.createTemp(
      'compaction_template_',
    );
    try {
      await withDatabase(
        () => target.open(templateDir.path, disableAutoCompaction: true),
        (db) async {
          await db.writeBatch(values);
          await db.deleteAll?.call(deletedKeys);
          await db.flush();
        },
      );
      final uncompactedSize = databaseSize(templateDir.path);

      stdout.write('${target.name} · ${Scenario.compactionTime.label} … ');
      final compactionTime = await _averageCompactionTime(
        target,
        templateDir,
        uncompactedSize,
      );
      final timeResult = BenchmarkResult(
        Scenario.compactionTime,
        target.name,
        value: compactionTime,
      );
      results.add(timeResult);
      stdout.writeln(
        compactionTime == null
            ? timeResult.displayValue
            : '${timeResult.displayValue} ms',
      );

      stdout.write('${target.name} · ${Scenario.compactionPeak.label} … ');
      final compactionPeak = compactionTime == null
          ? null
          : await measureCompactionMemory(index, templateDir);
      final peakResult = BenchmarkResult(
        Scenario.compactionPeak,
        target.name,
        value: compactionPeak,
      );
      results.add(peakResult);
      stdout.writeln(
        compactionPeak == null
            ? peakResult.displayValue
            : '${peakResult.displayValue} MiB',
      );
    } finally {
      deleteDatabase(templateDir.path);
      await target.close?.call();
    }
  }
  return results;
}

Future<int?> _averageCompactionTime(
  Target target,
  Directory templateDir,
  int uncompactedSize,
) async {
  try {
    return averageSamples(
      await collectSamples(
        () => _measureCompaction(target, templateDir, uncompactedSize),
      ),
    );
  } on TimeLimitExceeded {
    return null;
  }
}

Future<int> _measureCompaction(
  Target target,
  Directory templateDir,
  int uncompactedSize,
) async {
  final runDir = await Directory.current.createTemp('compaction_run_');
  try {
    copyDirectory(templateDir, runDir);
    final elapsed = await withDatabase(
      () => target.open(runDir.path, disableAutoCompaction: true),
      (db) async {
        final compact = db.compact;
        if (compact == null) {
          throw StateError('${target.name} does not support compaction');
        }
        final stopwatch = Stopwatch()..start();
        await compact();
        stopwatch.stop();
        if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
        return stopwatch.elapsedMicroseconds;
      },
    );

    await withDatabase(
      () => target.open(runDir.path, disableAutoCompaction: true),
      (db) async => checkCount(await db.readAfterOpen(), compactionLiveCount),
    );
    if (databaseSize(runDir.path) > uncompactedSize) {
      throw StateError('Compacted database grew for ${target.name}');
    }
    return elapsed;
  } finally {
    deleteDatabase(runDir.path);
  }
}
