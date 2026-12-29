import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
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
    var recoveryOffset = -1;
    var hasDeferredError = false;

    while (reader.availableBytes != 0) {
      final frameOffset = reader.usedBytes;

      final frame = reader.readFrame(
        cipher: cipher,
        keyCrc: keyCrc,
        lazy: false,
        frameOffset: frameOffset,
        verbatim: verbatim,
        deferErrors: true,
      );
      if (frame == null) {
        recoveryOffset = frameOffset;
        break;
      }

      if (frame.value is DeferredReadError) {
        hasDeferredError = true;
      }

      keystore.insert(frame, notify: false);
    }

    if (hasDeferredError) {
      for (final frame in keystore.frames) {
        final value = frame.value;
        if (value is DeferredReadError) {
          Error.throwWithStackTrace(value.error, value.stackTrace);
        }
      }
    }

    return recoveryOffset;
  }
}
