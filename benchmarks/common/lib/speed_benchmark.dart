import 'dart:io';

import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/report.dart';
import 'package:storage_benchmark/target.dart';
import 'package:storage_benchmark/test_model.dart';

/// Times batch writes, reopening for a read, random lookups, and individual writes.
Future<List<BenchmarkResult>> runSpeedBenchmarks(List<Target> targets) async {
  final results = <BenchmarkResult>[];
  final scenarios = Scenario.values.where(
    (scenario) => scenario.workload == Workload.standard,
  );
  final values = testModels(recordCount);
  final individualValues = values.take(individualWriteCount).toList();
  final lookupKeys = sampleKeys(randomReadCount, recordCount);

  for (final target in targets) {
    await target.initialize?.call();
    final fixtureDir = await Directory.current.createTemp('speed_fixture_');
    final individualDir = await Directory.current.createTemp(
      'speed_individual_',
    );
    try {
      var batchTimedOut = false;
      for (final scenario in scenarios) {
        stdout.write('${target.name} · ${scenario.label} … ');
        final skip =
            batchTimedOut &&
            (scenario == Scenario.openAndRead ||
                scenario == Scenario.randomRead);
        final time = skip
            ? null
            : await _averageTime(
                target,
                scenario,
                fixtureDir: fixtureDir,
                individualDir: individualDir,
                values: values,
                individualValues: individualValues,
                lookupKeys: lookupKeys,
              );
        if (scenario == Scenario.batchWrite && time == null) {
          batchTimedOut = true;
        }
        final result = BenchmarkResult(scenario, target.name, value: time);
        results.add(result);
        stdout.writeln(
          time == null ? result.displayValue : '${result.displayValue} ms',
        );
      }
    } finally {
      deleteDatabase(fixtureDir.path);
      deleteDatabase(individualDir.path);
      await target.close?.call();
    }
  }
  return results;
}

Future<int?> _averageTime(
  Target target,
  Scenario scenario, {
  required Directory fixtureDir,
  required Directory individualDir,
  required List<TestModel> values,
  required List<TestModel> individualValues,
  required List<String> lookupKeys,
}) async {
  try {
    return averageSamples(
      await collectSamples(
        () => _measure(
          target,
          scenario,
          fixtureDir: fixtureDir,
          individualDir: individualDir,
          values: values,
          individualValues: individualValues,
          lookupKeys: lookupKeys,
        ),
      ),
    );
  } on TimeLimitExceeded {
    return null;
  }
}

/// Batch writes populate [fixtureDir] so open and random read reuse it.
Future<int> _measure(
  Target target,
  Scenario scenario, {
  required Directory fixtureDir,
  required Directory individualDir,
  required List<TestModel> values,
  required List<TestModel> individualValues,
  required List<String> lookupKeys,
}) {
  final stopwatch = Stopwatch();
  final dir = scenario == Scenario.individualWrite ? individualDir : fixtureDir;
  if (scenario == Scenario.batchWrite || scenario == Scenario.individualWrite) {
    deleteDatabase(dir.path);
    dir.createSync(recursive: true);
  }
  if (scenario == Scenario.openAndRead) stopwatch.start();

  return withDatabase(() => target.open(dir.path), (db) async {
    stopwatch.start();
    switch (scenario) {
      case Scenario.batchWrite:
        await db.writeBatch(values);
      case Scenario.openAndRead:
        checkCount(await db.readAfterOpen(), recordCount);
      case Scenario.randomRead:
        for (final key in lookupKeys) {
          if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
          final value = await db.get(key);
          if (value == null || value.id != key) {
            throw StateError(
              'Random read mismatch for $key in ${target.name}: ${value?.id}',
            );
          }
        }
      case Scenario.individualWrite:
        for (final value in individualValues) {
          if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
          await db.put(value);
        }
        await db.flush();
      default:
        throw ArgumentError.value(scenario, 'scenario');
    }
    stopwatch.stop();
    if (stopwatch.elapsed >= timeLimit) throw TimeLimitExceeded();
    return stopwatch.elapsedMicroseconds;
  });
}
