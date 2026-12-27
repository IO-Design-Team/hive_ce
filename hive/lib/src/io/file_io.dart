import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Only the dedicated Hive worker switches to [FileIo.sync].
FileIo fileIo = FileIo.async;

/// Not part of public API.
enum FileIo {
  /// Non-blocking I/O on the main isolate.
  async,

  /// Blocking I/O in the Hive worker.
  sync;

  bool get _sync => this == sync;

  /// Not part of public API.
  FutureOr<FileSystemEntity> delete(File file) =>
      _sync ? (file..deleteSync()) : file.delete();

  /// Not part of public API.
  FutureOr<File> rename(File file, String newPath) =>
      _sync ? file.renameSync(newPath) : file.rename(newPath);

  /// Not part of public API.
  FutureOr<RandomAccessFile> open(File file, {FileMode mode = FileMode.read}) =>
      _sync ? file.openSync(mode: mode) : file.open(mode: mode);

  /// Not part of public API.
  FutureOr<Uint8List> readAsBytes(File file) =>
      _sync ? file.readAsBytesSync() : file.readAsBytes();

  /// Not part of public API.
  FutureOr<int> length(RandomAccessFile raf) =>
      _sync ? raf.lengthSync() : raf.length();

  /// Not part of public API.
  FutureOr<RandomAccessFile> setPosition(RandomAccessFile raf, int position) =>
      _sync ? (raf..setPositionSync(position)) : raf.setPosition(position);

  /// Not part of public API.
  FutureOr<Uint8List> read(RandomAccessFile raf, int count) =>
      _sync ? raf.readSync(count) : raf.read(count);

  /// Not part of public API.
  FutureOr<int> readInto(RandomAccessFile raf, List<int> buffer, int start) =>
      _sync ? raf.readIntoSync(buffer, start) : raf.readInto(buffer, start);

  /// Not part of public API.
  FutureOr<RandomAccessFile> writeFrom(
    RandomAccessFile raf,
    List<int> buffer,
  ) =>
      _sync ? (raf..writeFromSync(buffer)) : raf.writeFrom(buffer);

  /// Not part of public API.
  FutureOr<RandomAccessFile> truncate(RandomAccessFile raf, int length) =>
      _sync ? (raf..truncateSync(length)) : raf.truncate(length);

  /// Not part of public API.
  FutureOr<RandomAccessFile> flush(RandomAccessFile raf) =>
      _sync ? (raf..flushSync()) : raf.flush();

  /// Not part of public API.
  FutureOr<void> close(RandomAccessFile raf) {
    if (_sync) {
      raf.closeSync();
      return null;
    }
    return raf.close();
  }
}
