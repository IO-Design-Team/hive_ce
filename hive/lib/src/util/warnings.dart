part of 'logger.dart';

/// Warnings emitted by Hive.
enum HiveWarning {
  /// Writing an integer that may lose precision.
  bigInt,

  /// Accessing Hive from an unsafe isolate.
  unsafeIsolate,

  /// Opening a box with Hive after using IsolatedHive.
  unmatchedIsolation,

  /// Using IsolatedHive without an isolate name server.
  noIsolateNameServer,

  /// Recomputing the CRC for an older encrypted frame.
  crcRecompute(once: true);

  const HiveWarning({this.once = false});

  /// Whether this warning should only be logged once per isolate.
  final bool once;

  /// The warning text for the current isolate.
  String get message => switch (this) {
        bigInt => _bigIntMessage,
        unsafeIsolate => _unsafeIsolateMessage,
        unmatchedIsolation => _unmatchedIsolationMessage,
        noIsolateNameServer => _noIsolateNameServerMessage,
        crcRecompute => _crcRecomputeMessage,
      };
}

const _bigIntMessage =
    'WARNING: Writing integer values greater than 2^53 will result in precision loss.'
    ' This is due to Hive storing all numbers as 64 bit floats.'
    ' Consider using a BigInt.';

final _unsafeIsolateMessage = '''
⚠️ WARNING: HIVE MULTI-ISOLATE RISK DETECTED ⚠️

Accessing Hive from an unsafe isolate (current isolate: "$isolateDebugName")
This can lead to DATA CORRUPTION as Hive boxes are not designed for concurrent
access across isolates. Each isolate would maintain its own box cache,
potentially causing data inconsistency and corruption.

RECOMMENDED ACTIONS:
- Use IsolatedHive instead

''';

const _unmatchedIsolationMessage = '''
⚠️ WARNING: HIVE MULTI-ISOLATE RISK DETECTED ⚠️

You are opening this box with Hive, but this box was previously opened with
IsolatedHive. This can lead to DATA CORRUPTION as Hive boxes are not designed
for concurrent access across isolates. Each isolate would maintain its own box
cache, potentially causing data inconsistency and corruption.

RECOMMENDED ACTIONS:
- ALWAYS use IsolatedHive to perform box operations when working with multiple
  isolates
''';

const _noIsolateNameServerMessage = '''
⚠️ WARNING: HIVE MULTI-ISOLATE RISK DETECTED ⚠️

Using IsolatedHive without an IsolateNameServer is unsafe. This can lead to
DATA CORRUPTION as Hive boxes are not designed for concurrent access across
isolates. Using an IsolateNameServer allows IsolatedHive to maintain a single
isolate for all Hive operations.

RECOMMENDED ACTIONS:
- Initialize IsolatedHive with IsolatedHive.initFlutter from hive_ce_flutter
- Provide your own IsolateNameServer

''';

const _crcRecomputeMessage = 'WARNING: CRC recompute needed for frame.'
    ' This happens when IsolatedHive was used with encryption before it was properly handled.'
    ' IsolatedHive will continue to work, but read performance may be degraded for old entries.'
    ' To restore performance, rewrite all box entries.'
    ' This only needs to be done once.'
    '\n\nEXAMPLE:\n'
    '''
for (final key in await box.keys) {
  await box.put(key, await box.get(key));
}''';
