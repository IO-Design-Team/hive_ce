import 'package:hive_ce/src/isolate/isolate_debug_name/isolate_debug_name.dart';
import 'package:hive_ce/src/util/debug_utils.dart';
import 'package:meta/meta.dart';

part 'warnings.dart';

final _defaultLevel = kDebugMode ? LoggerLevel.debug : LoggerLevel.info;
final _warningFlags = List.filled(HiveWarning.values.length, true);
final _loggedWarnings = List.filled(HiveWarning.values.length, false);

/// Configures the logging behavior of Hive
abstract class Logger {
  /// The overall logging level
  static var level = _defaultLevel;

  /// If the big int warning is enabled
  static bool get bigIntWarning => HiveWarning.bigInt.enabled;
  static set bigIntWarning(bool value) => HiveWarning.bigInt.enabled = value;

  /// If the unsafe isolate warning is enabled
  static bool get unsafeIsolateWarning => HiveWarning.unsafeIsolate.enabled;
  static set unsafeIsolateWarning(bool value) =>
      HiveWarning.unsafeIsolate.enabled = value;

  /// If the unmatched isolation warning is enabled
  static bool get unmatchedIsolationWarning =>
      HiveWarning.unmatchedIsolation.enabled;
  static set unmatchedIsolationWarning(bool value) =>
      HiveWarning.unmatchedIsolation.enabled = value;

  /// If the no isolate name server warning is enabled
  static bool get noIsolateNameServerWarning =>
      HiveWarning.noIsolateNameServer.enabled;
  static set noIsolateNameServerWarning(bool value) =>
      HiveWarning.noIsolateNameServer.enabled = value;

  /// If the crc recompute warning is enabled
  static bool get crcRecomputeWarning => HiveWarning.crcRecompute.enabled;
  static set crcRecomputeWarning(bool value) =>
      HiveWarning.crcRecompute.enabled = value;

  static void _log(LoggerLevel logLevel, Object? message) {
    if (level.index <= logLevel.index) print(message);
  }

  /// Log a verbose message
  static void v(Object? message) => _log(LoggerLevel.verbose, message);

  /// Log a debug message
  static void d(Object? message) => _log(LoggerLevel.debug, message);

  /// Log an informational message
  static void i(Object? message) => _log(LoggerLevel.info, message);

  /// Log a warning message
  static void w(Object? message) => _log(LoggerLevel.warn, message);

  /// Log an error message
  static void e(Object? message) => _log(LoggerLevel.error, message);

  /// Log a message for an event that should not be possible
  static void wtf(Object? message) => print(message);
}

/// Logging levels for Hive
enum LoggerLevel {
  /// All log messages
  verbose,

  /// Debug log messages
  debug,

  /// Informational log messages
  info,

  /// Warnings
  warn,

  /// Errors
  error;
}

/// Handles warning suppression in the current isolate.
extension WarningLogging on HiveWarning {
  /// Whether this warning is enabled.
  bool get enabled => _warningFlags[index];
  set enabled(bool value) => _warningFlags[index] = value;

  /// Logs this warning if enabled, respecting [HiveWarning.once].
  void log() {
    if (!enabled || Logger.level.index > LoggerLevel.warn.index) return;
    if (once) {
      if (_loggedWarnings[index]) return;
      _loggedWarnings[index] = true;
    }
    print(message);
  }
}

/// The current isolate's logger settings in a sendable format for worker
/// isolates.
// Uses primitive types only so it can cross Isolate.spawnUri isolate groups.
Map<String, Object> get loggerConfig => {
      'level': Logger.level.name,
      'warnings': List<bool>.of(_warningFlags),
    };
set loggerConfig(Map<Object?, Object?> config) {
  Logger.level = LoggerLevel.values.byName(config['level'] as String);
  _warningFlags.setRange(
    0,
    _warningFlags.length,
    (config['warnings'] as List).cast<bool>(),
  );
}

/// Restores defaults between tests.
@visibleForTesting
void resetLogger() {
  Logger.level = _defaultLevel;
  _warningFlags.fillRange(0, _warningFlags.length, true);
  _loggedWarnings.fillRange(0, _loggedWarnings.length, false);
}
