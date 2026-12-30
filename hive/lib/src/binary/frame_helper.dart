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
    final failedFrames = Set<Frame>.identity();
    var recoveryOffset = -1;

    while (reader.availableBytes != 0) {
      final frameOffset = reader.usedBytes;

      final frame = reader.readFrame(
        cipher: cipher,
        keyCrc: keyCrc,
        lazy: false,
        frameOffset: frameOffset,
        verbatim: verbatim,
        failedFrames: failedFrames,
      );
      if (frame == null) {
        recoveryOffset = frameOffset;
        break;
      }

      failedFrames.remove(keystore.insert(frame, notify: false));
    }

    if (failedFrames.isNotEmpty) {
      // Reproduce the first live error without retaining every stack trace.
      final frame = failedFrames.first;
      BinaryReaderImpl(bytes, registry)
        ..skip(frame.offset)
        ..readFrame(cipher: cipher, keyCrc: keyCrc);
      // Even if the adapter succeeds on retry, the keystore has a placeholder.
      throw HiveError('Could not read value for key ${frame.key}.');
    }

    return recoveryOffset;
  }
}
