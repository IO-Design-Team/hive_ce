import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/src/io/file_io.dart';
import 'package:meta/meta.dart';

const _maxAttempts = 5;
const _initialRetryDelay = Duration(milliseconds: 10);
const _copyBufferSize = 64 * 1024;

// Windows system error codes
const _winAccessDenied = 5;
const _winNotSameDevice = 17;
const _winSharingViolation = 32;

// POSIX errno
const _posixExdev = 18;

/// Not part of public API.
@visibleForTesting
bool? isWindowsOverride;

bool get _isWindows => isWindowsOverride ?? Platform.isWindows;

bool _isWindowsTransientError(FileSystemException e) {
  if (!_isWindows) return false;
  final code = e.osError?.errorCode;
  return code == _winAccessDenied || code == _winSharingViolation;
}

bool _isCrossDeviceError(FileSystemException e) {
  final code = e.osError?.errorCode;
  return _isWindows ? code == _winNotSameDevice : code == _posixExdev;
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

/// Deletes [file] with retries, ignoring failures.
///
/// Not part of public API.
Future<void> deleteFileBestEffort(File file) async {
  try {
    await deleteFileWithRetry(file);
  } catch (_) {}
}

Future<void> _copyFile(File source, File target) async {
  final sourceRaf = await fileIo.open(source);
  try {
    final targetRaf = await fileIo.open(target, mode: FileMode.write);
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
      await fileIo.close(targetRaf);
    } catch (_) {
      try {
        await fileIo.close(targetRaf);
      } catch (_) {}
      await deleteFileBestEffort(target);
      rethrow;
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
  Future<void> Function()? deleteTarget,
}) async {
  try {
    return await _retryWindowsTransient(
      () => fileIo.rename(source, target.path),
    );
  } on FileSystemException catch (e) {
    if (!_isCrossDeviceError(e)) rethrow;
  }

  if (deleteTarget != null) {
    await deleteTarget();
    try {
      return await _retryWindowsTransient(
        () => fileIo.rename(source, target.path),
      );
    } on FileSystemException catch (e) {
      if (!_isCrossDeviceError(e)) rethrow;
    }
  }

  await _copyFile(source, target);
  await deleteFileBestEffort(source);
  return target;
}
