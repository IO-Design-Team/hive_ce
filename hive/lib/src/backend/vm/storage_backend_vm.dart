import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/lock_props.dart';
import 'package:hive_ce/src/backend/storage_backend.dart';
import 'package:hive_ce/src/backend/vm/read_write_sync.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/keystore.dart';
import 'package:hive_ce/src/io/buffered_file_reader.dart';
import 'package:hive_ce/src/io/buffered_file_writer.dart';
import 'package:hive_ce/src/io/file_io.dart';
import 'package:hive_ce/src/io/frame_io_helper.dart';
import 'package:hive_ce/src/util/extensions.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:meta/meta.dart';

extension on Frame {
  /// The frame length, which is only set once the frame has been read from or
  /// written to disk
  int get requireLength => length ?? (throw HiveError('Frame has no length.'));
}

/// Storage backend for the Dart VM
class StorageBackendVm extends StorageBackend {
  static const _writeBatchThreshold = 64 * 1024;
  static const _winErrorAccessDenied = 5;
  static const _winErrorNotSameDevice = 17;
  static const _winErrorSharingViolation = 32;
  static const _winRetryableRenameErrors = {
    _winErrorAccessDenied,
    _winErrorSharingViolation,
  };

  final File _file;
  final File _lockFile;
  final bool _crashRecovery;
  final HiveCipher? _cipher;
  final int? _keyCrc;
  final FrameIoHelper _frameHelper;

  final ReadWriteSync _sync;
  final bool _isWindows;

  /// Not part of public API
  ///
  /// Not `late final` for testing
  @visibleForTesting
  late RandomAccessFile readRaf;

  /// Not part of public API
  ///
  /// Not `late final` for testing
  @visibleForTesting
  late RandomAccessFile writeRaf;

  /// Not part of public API
  @visibleForTesting
  RandomAccessFile? lockRaf;

  /// Not part of public API
  @visibleForTesting
  var writeOffset = 0;

  var _readOffset = -1;

  /// Not part of public API
  @visibleForTesting
  late final TypeRegistry registry;

  Future<void>? _compactionFuture;

  ReusableBinaryWriter? _writer;
  List<_PendingWrite>? _pendingWrites;

  /// Not part of public API
  StorageBackendVm(
    this._file,
    this._lockFile,
    this._crashRecovery,
    this._cipher,
    this._keyCrc,
  )   : _frameHelper = FrameIoHelper(),
        _sync = ReadWriteSync(),
        _isWindows = Platform.isWindows;

  /// Not part of public API
  StorageBackendVm.debug(
    this._file,
    this._lockFile,
    this._crashRecovery,
    this._cipher,
    this._keyCrc,
    this._frameHelper,
    this._sync, {
    bool? isWindows,
  }) : _isWindows = isWindows ?? Platform.isWindows;

  @override
  String get path => _file.path;

  @override
  var supportsCompaction = true;

  /// Not part of public API
  Future open() async {
    readRaf = await fileIo.open(_file);
    _readOffset = 0;
    writeRaf = await fileIo.open(_file, mode: FileMode.writeOnlyAppend);
    writeOffset = await fileIo.length(writeRaf);
  }

  @override
  Future<void> initialize(
    TypeRegistry registry,
    Keystore keystore,
    bool lazy, {
    bool isolated = false,
  }) async {
    this.registry = registry;

    if (_lockFile.existsSync()) {
      late final LockProps props;
      try {
        props = LockProps.fromJson(jsonDecode(_lockFile.readAsStringSync()));
      } catch (_) {
        props = LockProps();
      }
      if (Logger.unmatchedIsolationWarning && props.isolated && !isolated) {
        Logger.w(HiveWarning.unmatchedIsolation);
      }
    }

    final raf = await fileIo.open(_lockFile, mode: FileMode.write);
    try {
      raf.writeStringSync(jsonEncode(LockProps(isolated: isolated)));
      raf.flushSync();
      await raf.lock();
    } catch (_) {
      await raf.close();
      rethrow;
    }
    lockRaf = raf;

    int recoveryOffset;
    if (!lazy) {
      recoveryOffset = await _frameHelper.framesFromFile(
        path,
        keystore,
        registry,
        _cipher,
        _keyCrc,
        verbatim: isolated,
      );
    } else {
      recoveryOffset =
          await _frameHelper.keysFromFile(path, keystore, _cipher, _keyCrc);
    }

    if (recoveryOffset != -1) {
      // A crash can only leave an incomplete frame at the end of the file. A
      // complete first frame that can't be read likely means a wrong cipher.
      if (recoveryOffset == 0) {
        await readRaf.setPosition(0);
        final header = await readRaf.read(4);
        _readOffset = header.length;
        if (header.length == 4 && header.readUint32(0) <= writeOffset) {
          throw HiveError(
            'Could not read the box. The encryption cipher may be wrong or the '
            'box may be corrupted.',
          );
        }
      }

      if (_crashRecovery) {
        Logger.i('Recovering corrupted box.');
        await writeRaf.truncate(recoveryOffset);
        await writeRaf.setPosition(recoveryOffset);
        writeOffset = recoveryOffset;
      } else {
        throw HiveError('Wrong checksum in hive file. Box may be corrupted.');
      }
    }
  }

  @override
  Future<dynamic> readValue(Frame frame, {bool verbatim = false}) {
    return _sync.syncRead(() async {
      final length = frame.requireLength;
      final offset = frame.offset;
      final Uint8List bytes;
      try {
        if (_readOffset != offset) {
          final seek = fileIo.setPosition(readRaf, offset);
          if (seek is Future) await seek;
        }
        final result = fileIo.read(readRaf, length);
        bytes = result is Future ? await result : result;
        _readOffset = offset + bytes.length;
      } catch (_) {
        _readOffset = -1;
        rethrow;
      }

      final reader = BinaryReaderImpl(bytes, registry);
      final readFrame = reader.readFrame(
        cipher: _cipher,
        keyCrc: _keyCrc,
        lazy: false,
        verbatim: verbatim,
      );

      if (readFrame == null) {
        throw HiveError(
          'Could not read value from box. Maybe your box is corrupted.',
        );
      }

      return readFrame.value;
    });
  }

  @override
  Future<void> writeFrames(List<Frame> frames, {bool verbatim = false}) {
    final entry = _PendingWrite(frames, verbatim: verbatim);
    final batch = _pendingWrites ??= [];
    batch.add(entry);
    if (batch.length == 1) {
      // syncWrite waits for the lock, so other calls can join this batch.
      unawaited(_sync.syncWrite(() => _flushWriteBatch(batch)));
    }
    return entry.completer.future;
  }

  Future<void> _flushWriteBatch(List<_PendingWrite> batch) async {
    if (identical(_pendingWrites, batch)) {
      _pendingWrites = null;
    }

    final writerPool = _writer ??= ReusableBinaryWriter(registry);
    final writer = writerPool.acquire();
    try {
      var start = 0;
      while (start < batch.length) {
        writer.truncateTo(0);
        var end = start;
        // Only split between requests so a putAll stays together.
        while (end < batch.length && writer.offset < _writeBatchThreshold) {
          final entry = batch[end++];
          final startOffset = writer.offset;
          try {
            for (final frame in entry.frames) {
              frame.length = writer.writeFrame(
                frame,
                cipher: _cipher,
                keyCrc: _keyCrc,
                verbatim: entry.verbatim,
              );
            }
          } catch (e, st) {
            writer.truncateTo(startOffset);
            entry.error = AsyncError(e, st);
          }
        }

        AsyncError? writeError;
        if (writer.offset > 0) {
          try {
            final write = fileIo.writeFrom(writeRaf, writer.toBytes());
            if (write is Future) await write;
          } catch (e, st) {
            writeError = AsyncError(e, st);
            // Fail all remaining requests without appending after a failed write.
            end = batch.length;
            try {
              await fileIo.truncate(writeRaf, writeOffset);
              await fileIo.setPosition(writeRaf, writeOffset);
            } catch (_) {}
          }
        }

        // Keystore commits or cancels the oldest pending transaction first.
        while (start < end) {
          final entry = batch[start++];
          final error = entry.error ?? writeError;
          if (error != null) {
            entry.completer.completeError(error.error, error.stackTrace);
          } else {
            for (final frame in entry.frames) {
              frame.offset = writeOffset;
              writeOffset += frame.requireLength;
            }
            entry.completer.complete();
          }
        }
      }
    } finally {
      writerPool.release(writer);
    }
  }

  @override
  Future<void> compact(Iterable<Frame> frames) {
    if (_compactionFuture case final future?) return future;
    _pendingWrites = null;

    return _compactionFuture = _sync.syncReadWrite(() async {
      _readOffset = -1;
      await fileIo.setPosition(readRaf, 0);
      final reader = BufferedFileReader(readRaf);

      final fileDirectory = path.substring(0, path.length - 5);
      final compactFile = File('$fileDirectory.hivec');
      final compactRaf = await fileIo.open(compactFile, mode: FileMode.write);
      final writer = BufferedFileWriter(compactRaf);

      final sortedFrames = frames.toList();
      sortedFrames.sort((a, b) => a.offset.compareTo(b.offset));
      var writeSucceeded = false;
      try {
        for (final frame in sortedFrames) {
          if (frame.offset == -1) continue; // Frame has not been written yet
          if (frame.offset != reader.offset) {
            final skip = frame.offset - reader.offset;
            if (skip > 0 && reader.remainingInBuffer >= skip) {
              reader.skip(skip);
            } else {
              await reader.seekTo(frame.offset);
            }
          }

          final length = frame.requireLength;
          if (reader.remainingInBuffer < length) {
            if (await reader.loadBytes(length) < length) {
              throw HiveError('Could not compact box: Unexpected EOF.');
            }
          }
          final write = writer.write(reader.viewBytes(length));
          if (write != null) await write;
        }
        final flushWriter = writer.flush();
        if (flushWriter != null) await flushWriter;
        // Flush to the storage device before the file replaces the box file,
        // otherwise the box can be empty after a power loss
        await fileIo.flush(compactRaf);
        writeSucceeded = true;
      } finally {
        await fileIo.close(compactRaf);
        if (!writeSucceeded) {
          await fileIo.delete(compactFile);
        }
      }

      await fileIo.close(readRaf);
      await fileIo.close(writeRaf);

      try {
        await _renameCompactFile(compactFile);
      } on FileSystemException catch (e) {
        await fileIo.delete(compactFile);
        if (!_isWindows || e.osError?.errorCode != _winErrorNotSameDevice) {
          rethrow;
        }

        // A cross-device rename can't safely replace the original box.
        supportsCompaction = false;
        Logger.w(
          'Windows reported a cross-device rename for $path. '
          'Skipping compaction until the box is reopened.',
        );
        return;
      } finally {
        await open();
      }

      var offset = 0;
      for (final frame in sortedFrames) {
        if (frame.offset == -1) continue;
        frame.offset = offset;
        offset += frame.requireLength;
      }
    }).whenComplete(() => _compactionFuture = null);
  }

  Future<void> _renameCompactFile(File compactFile) async {
    var delay = const Duration(milliseconds: 10);
    for (var attempt = 1;; attempt++) {
      try {
        await fileIo.rename(compactFile, path);
        return;
      } on FileSystemException catch (e) {
        if (!_isWindows ||
            attempt >= 5 ||
            !_winRetryableRenameErrors.contains(e.osError?.errorCode)) {
          rethrow;
        }
        await Future<void>.delayed(delay);
        delay *= 2;
      }
    }
  }

  @override
  Future<void> clear() {
    _pendingWrites = null;
    return _sync.syncReadWrite(() async {
      await fileIo.truncate(writeRaf, 0);
      await fileIo.setPosition(writeRaf, 0);
      writeOffset = 0;
    });
  }

  Future _closeInternal() async {
    _writer?.clear();
    await fileIo.close(readRaf);
    await fileIo.close(writeRaf);

    final lockRaf = this.lockRaf;
    if (lockRaf != null) {
      await fileIo.close(lockRaf);
      await fileIo.delete(_lockFile);
    }
  }

  @override
  Future<void> close() {
    _pendingWrites = null;
    return _sync.syncReadWrite(_closeInternal);
  }

  @override
  Future<void> deleteFromDisk() {
    _pendingWrites = null;
    return _sync.syncReadWrite(() async {
      await _closeInternal();
      await fileIo.delete(_file);
    });
  }

  @override
  Future<void> flush() {
    _pendingWrites = null;
    return _sync.syncWrite(() async {
      await fileIo.flush(writeRaf);
    });
  }
}

final class _PendingWrite {
  final List<Frame> frames;
  final bool verbatim;
  final completer = Completer<void>();
  AsyncError? error;

  _PendingWrite(this.frames, {required this.verbatim});
}
