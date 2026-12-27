import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/src/io/file_io.dart';

/// Not part of public API
class BufferedFileWriter {
  static const _defaultMaxBufferSize = 64000;

  final RandomAccessFile _file;

  final Uint8List _buffer;

  var _offset = 0;

  /// Not part of public API
  BufferedFileWriter(this._file, [int maxBufferSize = _defaultMaxBufferSize])
      : _buffer = Uint8List(maxBufferSize);

  /// Not part of public API
  Future<void>? write(List<int> bytes) {
    final length = bytes.length;
    if (length == 0) return null;

    if (_offset + length > _buffer.length) {
      final pending = flush();
      if (pending != null) return _finishWrite(pending, bytes);
    }

    if (length >= _buffer.length) {
      return _writeFrom(bytes);
    }

    _buffer.setRange(_offset, _offset + length, bytes);
    _offset += length;
    return _offset == _buffer.length ? flush() : null;
  }

  Future<void> _finishWrite(Future<void> pending, List<int> bytes) async {
    await pending;
    final write = this.write(bytes);
    if (write != null) await write;
  }

  /// Not part of public API
  Future<void>? flush() {
    if (_offset == 0) return null;
    final length = _offset;
    _offset = 0;
    return _writeFrom(Uint8List.sublistView(_buffer, 0, length));
  }

  Future<void>? _writeFrom(List<int> bytes) {
    final write = fileIo.writeFrom(_file, bytes);
    return write is Future<RandomAccessFile> ? write : null;
  }
}
