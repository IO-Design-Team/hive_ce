import 'dart:async';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/keystore.dart';

/// Not part of public API
class FrameHelper {
  /// Not part of public API
  int framesFromBytes(
    Uint8List bytes,
    Keystore keystore,
    TypeRegistry registry,
    HiveCipher? cipher,
    int? keyCrc, {
    bool verbatim = false,
  }) {
    final reader = BinaryReaderImpl(bytes, registry);
    final errors = Map<Frame, AsyncError>.identity();
    var recoveryOffset = -1;

    while (reader.availableBytes != 0) {
      final frameOffset = reader.usedBytes;

      final frame = reader.readFrame(
        cipher: cipher,
        keyCrc: keyCrc,
        lazy: false,
        frameOffset: frameOffset,
        verbatim: verbatim,
        deferredErrors: errors,
      );
      if (frame == null) {
        recoveryOffset = frameOffset;
        break;
      }

      final previous = keystore.insert(frame, notify: false);
      if (previous != null && errors.isNotEmpty) errors.remove(previous);
    }

    if (errors.isNotEmpty) {
      final error = errors.values.first;
      Error.throwWithStackTrace(error.error, error.stackTrace);
    }

    return recoveryOffset;
  }
}
