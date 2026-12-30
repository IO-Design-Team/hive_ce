import 'package:hive_ce/src/util/logger.dart';
import 'package:test/test.dart';

import '../../util/print_utils.dart';

void main() {
  setUp(() {
    Logger.level = LoggerLevel.verbose;
  });

  tearDown(resetLogger);

  test('verbose', () async {
    final output1 = await captureOutput(() => Logger.v('verbose')).first;
    expect(output1, contains('verbose'));

    Logger.level = LoggerLevel.debug;
    final output2 = await captureOutput(() => Logger.v('verbose')).toList();
    expect(output2, isEmpty);
  });

  test('debug', () async {
    final output1 = await captureOutput(() => Logger.d('debug')).first;
    expect(output1, contains('debug'));

    Logger.level = LoggerLevel.info;
    final output2 = await captureOutput(() => Logger.d('debug')).toList();
    expect(output2, isEmpty);
  });

  test('info', () async {
    final output1 = await captureOutput(() => Logger.i('info')).first;
    expect(output1, contains('info'));

    Logger.level = LoggerLevel.warn;
    final output2 = await captureOutput(() => Logger.i('info')).toList();
    expect(output2, isEmpty);
  });

  test('warn', () async {
    final output1 = await captureOutput(() => Logger.w('warn')).first;
    expect(output1, contains('warn'));

    Logger.level = LoggerLevel.error;
    final output2 = await captureOutput(() => Logger.w('warn')).toList();
    expect(output2, isEmpty);
  });

  test('error', () async {
    final output1 = await captureOutput(() => Logger.e('error')).first;
    expect(output1, contains('error'));
  });

  test('wtf', () async {
    final output1 = await captureOutput(() => Logger.wtf('wtf')).first;
    expect(output1, contains('wtf'));
  });

  test('warning flags control the corresponding warnings', () async {
    Logger.bigIntWarning = false;
    Logger.unsafeIsolateWarning = false;
    Logger.unmatchedIsolationWarning = false;
    Logger.noIsolateNameServerWarning = false;
    Logger.crcRecomputeWarning = false;

    expect(HiveWarning.values.where((warning) => warning.enabled), isEmpty);
    expect(Logger.bigIntWarning, isFalse);
    expect(Logger.unsafeIsolateWarning, isFalse);
    expect(Logger.unmatchedIsolationWarning, isFalse);
    expect(Logger.noIsolateNameServerWarning, isFalse);
    expect(Logger.crcRecomputeWarning, isFalse);
    expect(await captureOutput(HiveWarning.bigInt.log).toList(), isEmpty);

    Logger.bigIntWarning = true;
    expect(Logger.bigIntWarning, isTrue);
    expect(
      await captureOutput(HiveWarning.bigInt.log).toList(),
      [HiveWarning.bigInt.message],
    );
  });

  test('loggerConfig round-trips without aliasing warning flags', () {
    Logger.level = LoggerLevel.warn;
    Logger.bigIntWarning = false;
    Logger.crcRecomputeWarning = false;

    final saved = loggerConfig;
    Logger.bigIntWarning = true;
    resetLogger();
    loggerConfig = saved;

    expect(Logger.level, LoggerLevel.warn);
    expect(Logger.bigIntWarning, isFalse);
    expect(Logger.crcRecomputeWarning, isFalse);
    expect(Logger.unsafeIsolateWarning, isTrue);
  });

  test('CRC warning logs once after suppression ends', () async {
    Logger.level = LoggerLevel.error;
    expect(await captureOutput(HiveWarning.crcRecompute.log).toList(), isEmpty);

    Logger.level = LoggerLevel.warn;
    final output = await captureOutput(() {
      HiveWarning.crcRecompute.log();
      HiveWarning.crcRecompute.log();
    }).toList();
    expect(output, [HiveWarning.crcRecompute.message]);
  });
}
