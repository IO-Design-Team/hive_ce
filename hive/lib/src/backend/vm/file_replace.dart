import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/src/io/file_io.dart';

const _maxAttempts = 5;
const _initialRetryDelay = Duration(milliseconds: 10);
const _copyBufferSize = 64 * 1024;

// Windows system error codes
const _winAccessDenied = 5;
const _winNotSameDevice = 17;
const _winSharingViolation = 32;

// POSIX errno
const _posixExdev = 18;

bool _isWindowsTransientError(FileSystemException e) {
  if (!Platform.isWindows) return false;
  final code = e.osError?.errorCode;
  return code == _winAccessDenied || code == _winSharingViolation;
}

bool _isCrossDeviceError(FileSystemException e) {
  final code = e.osError?.errorCode;
  return Platform.isWindows ? code == _winNotSameDevice : code == _posixExdev;
}

Future<T> _retryWindowsTransient<T>(FutureOr<T> Function() action) async {
  var delay = _initialRetryDelay;
  for (var attempt = 1;; attempt++) {
    try {
      return await action();
    } on FileSystemException catch (e) {
      if (attempt >= _maxAttempts || !_isWindowsTransientError(e)) {
        rethrow;
      }
      await Future<void>.delayed(delay);
      delay *= 2;
    }
  }
}

/// Deletes [file] with short retries on transient Windows file lock errors.
///
/// Not part of public API.
Future<void> deleteFileWithRetry(File file) async {
  await _retryWindowsTransient(() => fileIo.delete(file));
}

Future<void> _deleteBestEffort(File file) async {
  try {
    await deleteFileWithRetry(file);
  } catch (_) {}
}

Future<void> _copyFile(File source, File target) async {
  final sourceRaf = await fileIo.open(source);
  try {
    final targetRaf = await fileIo.open(target, mode: FileMode.write);
    var succeeded = false;
    try {
      final buffer = Uint8List(_copyBufferSize);
      while (true) {
        final bytesRead = await fileIo.readInto(sourceRaf, buffer, 0);
        if (bytesRead == 0) break;
        final chunk = bytesRead == buffer.length
            ? buffer
            : Uint8List.sublistView(buffer, 0, bytesRead);
        await fileIo.writeFrom(targetRaf, chunk);
      }
      await fileIo.flush(targetRaf);
      succeeded = true;
    } finally {
      if (succeeded) {
        await fileIo.close(targetRaf);
      } else {
        try {
          await fileIo.close(targetRaf);
        } catch (_) {}
        await _deleteBestEffort(target);
      }
    }
  } finally {
    await fileIo.close(sourceRaf);
  }
}

/// Moves [source] to [target], retrying transient Windows errors and falling
/// back to a stream copy across devices.
///
/// Not part of public API.
Future<File> replaceFile(
  File source,
  File target, {
  required bool targetExists,
  void Function()? onTargetDeleted,
}) async {
  try {
    return await _retryWindowsTransient(
      () => fileIo.rename(source, target.path),
    );
  } on FileSystemException catch (e) {
    if (!_isCrossDeviceError(e)) {
      if (targetExists) {
        await _deleteBestEffort(source);
      }
      rethrow;
    }
  } catch (_) {
    if (targetExists) {
      await _deleteBestEffort(source);
    }
    rethrow;
  }

  if (targetExists) {
    try {
      await deleteFileWithRetry(target);
    } catch (_) {
      await _deleteBestEffort(source);
      rethrow;
    }
    onTargetDeleted?.call();

    try {
      return await _retryWindowsTransient(
        () => fileIo.rename(source, target.path),
      );
    } on FileSystemException catch (e) {
      if (!_isCrossDeviceError(e)) rethrow;
    }
  }

  await _copyFile(source, target);
  await _deleteBestEffort(source);
  return target;
}
