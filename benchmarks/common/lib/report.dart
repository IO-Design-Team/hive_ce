import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:storage_benchmark/benchmark.dart';
import 'package:storage_benchmark/charts.dart';

enum Workload { standard, encrypted, compaction, largeValues, memory }

enum Scenario {
  batchWrite(
    'Batch write (10,000)',
    Workload.standard,
    valueCount: recordCount,
  ),
  openAndRead(
    'Open and read (10,000)',
    Workload.standard,
    valueCount: recordCount,
  ),
  randomRead(
    'Random reads (1,000)',
    Workload.standard,
    valueCount: randomReadCount,
  ),
  individualWrite(
    'Individual writes (1,000)',
    Workload.standard,
    valueCount: individualWriteCount,
  ),
  encryptedBatchWrite(
    'Encrypted batch write',
    Workload.encrypted,
    valueCount: recordCount,
  ),
  encryptedOpenAndRead(
    'Encrypted open and read',
    Workload.encrypted,
    valueCount: recordCount,
  ),
  compactionTime(
    'Compaction time',
    Workload.compaction,
    valueCount: compactionRecordCount,
  ),
  compactionPeak(
    'Compaction peak memory',
    Workload.compaction,
    speed: false,
    valueCount: compactionRecordCount,
  ),
  largeValueWrite(
    '1 MiB batch write',
    Workload.largeValues,
    valueCount: largeValueCount,
  ),
  largeValueOpen(
    '1 MiB reopen',
    Workload.largeValues,
    valueCount: largeValueCount,
  ),
  writePeak(
    'Batch write peak',
    Workload.memory,
    speed: false,
    valueCount: recordCount,
  ),
  openPeak('Open peak', Workload.memory, speed: false, valueCount: recordCount),
  readPeak(
    'Open and read peak',
    Workload.memory,
    speed: false,
    valueCount: recordCount,
  ),
  databaseSize(
    'Database size',
    Workload.memory,
    speed: false,
    valueCount: recordCount,
  );

  final String label;
  final Workload workload;
  final bool speed;
  final int valueCount;

  const Scenario(
    this.label,
    this.workload, {
    this.speed = true,
    required this.valueCount,
  });

  String get csvUnit => speed ? 'us' : 'bytes';
  String get displayUnit => speed ? 'ms' : 'MiB';

  String format(int value) => speed
      ? (value / 1000).toStringAsFixed(3)
      : (value / (1024 * 1024)).toStringAsFixed(2);
}

@immutable
class BenchmarkResult {
  final Scenario scenario;
  final String database;

  /// A timed-out speed measurement has no value.
  final int? value;

  const BenchmarkResult(this.scenario, this.database, {required this.value});

  factory BenchmarkResult.fromJson(Map<String, dynamic> json) =>
      BenchmarkResult(
        Scenario.values.byName(json['scenario'] as String),
        json['database'] as String,
        value: json['value'] as int?,
      );

  Map<String, Object?> toJson() => {
    'scenario': scenario.name,
    'database': database,
    'value': value,
  };

  String get displayValue => switch (value) {
    final int value => scenario.format(value),
    null => 'Timed out',
  };
}

List<BenchmarkResult> readResultFile(String path) {
  if (path.endsWith('.csv')) {
    return [
      for (final line in File(path).readAsLinesSync().skip(1))
        if (line.trim().isNotEmpty) _parseCsvRow(line),
    ];
  }
  return [
    for (final result in jsonDecode(File(path).readAsStringSync()) as List)
      BenchmarkResult.fromJson(result as Map<String, dynamic>),
  ];
}

BenchmarkResult _parseCsvRow(String line) {
  final match = RegExp(
    r'^([^,]+),"((?:[^"]|"")*)",\d+,[^,]+,(\d*),[^,]+$',
  ).firstMatch(line);
  if (match case final match?) {
    final scenario = match.group(1);
    final database = match.group(2);
    final rawValue = match.group(3);
    if (scenario != null && database != null && rawValue != null) {
      return BenchmarkResult(
        Scenario.values.byName(scenario),
        database.replaceAll('""', '"'),
        value: rawValue.isEmpty ? null : int.parse(rawValue),
      );
    }
  }
  throw FormatException('Invalid CSV benchmark row', line);
}

void writeResultFile(String path, List<BenchmarkResult> results) =>
    File(path).writeAsStringSync(jsonEncode(results));

void writeReport(List<BenchmarkResult> results) {
  List<Scenario> scenariosFor(Workload workload) => [
    for (final scenario in Scenario.values)
      if (scenario.workload == workload) scenario,
  ];
  List<BenchmarkResult> resultsFor(Workload workload) => [
    for (final result in results)
      if (result.scenario.workload == workload) result,
  ];

  final standard = resultsFor(Workload.standard);
  final encrypted = resultsFor(Workload.encrypted);
  final compaction = resultsFor(Workload.compaction);
  final largeValues = resultsFor(Workload.largeValues);
  final memory = resultsFor(Workload.memory);

  final markdown = StringBuffer('# Storage benchmarks\n\n')
    ..writeln(
      'Each result is the average of $benchmarkRuns runs. '
      'Standard, encrypted, and memory workloads use $recordCount structured objects.\n',
    )
    ..writeln('## Speed\n')
    ..writeln(
      'Open and read loads keys for lazy boxes and values for other databases. '
      'Bold marks the fastest time in each column.\n',
    )
    ..writeln(
      _table(standard, scenariosFor(Workload.standard), boldLowest: true),
    )
    ..writeln('## Encrypted storage (AES-256)\n')
    ..writeln(
      _table(encrypted, scenariosFor(Workload.encrypted), boldLowest: true),
    )
    ..writeln('## Compaction\n')
    ..writeln(
      'Compacts a database after writing $compactionRecordCount records and '
      'deleting $compactionDeletedCount ($compactionLiveCount live).\n',
    )
    ..writeln(
      _table(compaction, scenariosFor(Workload.compaction), boldLowest: true),
    )
    ..writeln('## Large binary values (32 × 1 MiB)\n')
    ..writeln(
      'Batch writes include any required flush. Reopen measures opening the database.\n',
    )
    ..writeln(
      _table(largeValues, scenariosFor(Workload.largeValues), boldLowest: true),
    )
    ..writeln('## Memory and database size\n')
    ..writeln(_table(memory, scenariosFor(Workload.memory), boldLowest: true));

  File('benchmark_results.md').writeAsStringSync(markdown.toString());
  File('benchmark_results.csv').writeAsStringSync(
    _csv([...standard, ...encrypted, ...compaction, ...largeValues, ...memory]),
  );
  writeCharts(results);
  stdout.writeln(
    'Results written to benchmark_results.md, benchmark_results.csv, and charts/',
  );
}

String _csv(Iterable<BenchmarkResult> results) {
  final csv = StringBuffer('scenario,database,values,unit,result,status\n');
  for (final row in results) {
    final name = row.database.replaceAll('"', '""');
    csv.writeln(
      [
        row.scenario.name,
        '"$name"',
        row.scenario.valueCount,
        row.scenario.csvUnit,
        row.value ?? '',
        row.value == null ? 'timedOut' : 'ok',
      ].join(','),
    );
  }
  return csv.toString();
}

String _table(
  Iterable<BenchmarkResult> results,
  Iterable<Scenario> columns, {
  bool boldLowest = false,
}) {
  final rows = <String, Map<Scenario, BenchmarkResult>>{};
  final best = <Scenario, int>{};
  for (final result in results) {
    (rows[result.database] ??= {})[result.scenario] = result;
    if (result.value case final int value when boldLowest) {
      final current = best[result.scenario];
      if (current == null || value < current) best[result.scenario] = value;
    }
  }

  final headers = columns.map(
    (scenario) => '${scenario.label} (${scenario.displayUnit})',
  );
  final table = StringBuffer()
    ..writeln('| Database | ${headers.join(' | ')} |')
    ..writeln('| --- | ${columns.map((_) => '---:').join(' | ')} |');
  for (final MapEntry(key: name, value: row) in rows.entries) {
    final cells = columns.map((scenario) {
      final result = row[scenario];
      if (result == null) return '—';
      final value = result.displayValue;
      return result.value != null && result.value == best[scenario]
          ? '**$value**'
          : value;
    });
    table.writeln('| $name | ${cells.join(' | ')} |');
  }
  return table.toString();
}
