import 'dart:async';
import 'dart:io';

import 'dart:typed_data';

import 'package:hive_ce/src/io/file_io.dart';
import 'package:meta/meta.dart';

/// Not part of public API
class BufferedFileReader {
  /// Not part of public API
  @visibleForTesting
  static const defaultChunkSize = 1000 * 64;

  /// Not part of public API
  @visibleForTesting
  final RandomAccessFile file;

  /// Not part of public API
  @visibleForTesting
  Uint8List buffer;

  var _bufferSize = 0;
  var _bufferOffset = 0;
  var _fileOffset = 0;

  /// Not part of public API
  int get remainingInBuffer => _bufferSize - _bufferOffset;

  /// Not part of public API
  int get offset => _fileOffset - remainingInBuffer;

  /// Not part of public API
  BufferedFileReader(this.file, [int bufferSize = defaultChunkSize])
      : buffer = Uint8List(bufferSize);

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  void skip(int bytes) {
    assert(bytes >= 0 && remainingInBuffer >= bytes);
    _bufferOffset += bytes;
  }

  /// Not part of public API
  Future<void>? seekTo(int offset) {
    assert(offset >= 0);
    final seek = fileIo.setPosition(file, offset);
    if (seek is Future) return _finishSeek(seek, offset);
    _resetBuffer(offset);
    return null;
  }

  Future<void> _finishSeek(FutureOr<RandomAccessFile> seek, int offset) async {
    await seek;
    _resetBuffer(offset);
  }

  void _resetBuffer(int offset) {
    _bufferOffset = 0;
    _bufferSize = 0;
    _fileOffset = offset;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  Uint8List viewBytes(int bytes) {
    assert(bytes >= 0 && remainingInBuffer >= bytes);
    final view = Uint8List.view(buffer.buffer, _bufferOffset, bytes);
    _bufferOffset += bytes;
    return view;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  Uint8List peekBytes(int bytes) {
    assert(bytes >= 0 && remainingInBuffer >= bytes);
    return Uint8List.view(buffer.buffer, _bufferOffset, bytes);
  }

  /// Not part of public API
  FutureOr<int> loadBytes(int bytes) {
    assert(bytes > 0);
    final remaining = remainingInBuffer;
    if (remaining >= bytes) {
      return remaining;
    }

    final oldBuffer = buffer;
    if (buffer.length < bytes) {
      buffer = Uint8List(bytes);
    }

    buffer.setRange(0, remaining, oldBuffer, _bufferOffset);
    _bufferOffset = 0;

    final read = fileIo.readInto(file, buffer, remaining);
    if (read is Future) return _finishLoad(read, remaining);
    return _recordRead(read, remaining);
  }

  Future<int> _finishLoad(FutureOr<int> read, int remaining) async =>
      _recordRead(await read, remaining);

  int _recordRead(int readBytes, int remaining) {
    _bufferSize = remaining + readBytes;
    _fileOffset += readBytes;
    return _bufferSize;
  }
}
