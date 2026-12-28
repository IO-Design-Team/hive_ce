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

    var recoveryOffset = -1;
    while (reader.availableBytes != 0) {
      final frameOffset = reader.usedBytes;

      final frame = reader.readFrame(
        cipher: cipher,
        keyCrc: keyCrc,
        lazy: !verbatim,
        frameOffset: frameOffset,
        verbatim: verbatim,
      );
      if (frame == null) {
        recoveryOffset = frameOffset;
        break;
      }

      keystore.insert(frame, notify: false);
    }

    if (!verbatim) {
      keystore.hydrateFrames((frame) {
        final value = reader.readFrameValue(
          frame.offset,
          frame.length!,
          cipher: cipher,
        );
        return Frame(
          frame.key,
          value,
          length: frame.length,
          offset: frame.offset,
        );
      });
    }

    return recoveryOffset;
  }
}
