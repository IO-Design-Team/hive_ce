import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

/// TODO: Document this!
extension IDBRequestExtension on IDBRequest {
  /// TODO: Document this!
  Future<T> asFuture<T extends JSAny?>() {
    final completer = Completer<T>();
    late final EventListener onSuccess;
    late final EventListener onError;
    void cleanup() {
      removeEventListener('success', onSuccess);
      removeEventListener('error', onError);
    }

    onSuccess = (Event e) {
      cleanup();
      if (!completer.isCompleted) completer.complete(result as T);
    }.toJS;
    onError = (Event e) {
      cleanup();
      if (!completer.isCompleted) {
        completer.completeError(
          error ?? StateError('IDBRequest failed without an error'),
        );
      }
    }.toJS;
    addEventListener('success', onSuccess);
    addEventListener('error', onError);
    return completer.future;
  }
}

/// TODO: Document this!
extension IDBObjectStoreExtension on IDBObjectStore {
  /// TODO: Document this!
  Stream<IDBCursorWithValue> iterate() {
    final controller = StreamController<IDBCursorWithValue>();
    final request = openCursor();
    request.onsuccess = (Event e) {
      final cursor = (e.target as IDBRequest).result as IDBCursorWithValue?;
      if (cursor == null) {
        controller.close();
        return;
      }
      controller.add(cursor);
      cursor.continue_();
    }.toJS;
    request.onerror = (Event e) {
      controller.addError(
        request.error ?? StateError('IDBRequest failed without an error'),
      );
    }.toJS;
    return controller.stream;
  }
}

/// Extensions for [IDBTransaction]
extension IDBTransactionExtension on IDBTransaction {
  /// Returns a [Future] that completes when this transaction completes, or
  /// completes with an error if the transaction aborts.
  Future<void> asFuture() {
    final completer = Completer<void>();
    late final EventListener onComplete;
    late final EventListener onAbort;
    void cleanup() {
      removeEventListener('complete', onComplete);
      removeEventListener('abort', onAbort);
    }

    onComplete = (Event e) {
      cleanup();
      if (!completer.isCompleted) completer.complete();
    }.toJS;
    onAbort = (Event e) {
      cleanup();
      if (!completer.isCompleted) {
        completer.completeError(
          error ?? StateError('IDBTransaction aborted without an error'),
        );
      }
    }.toJS;
    addEventListener('complete', onComplete);
    addEventListener('abort', onAbort);
    return completer.future;
  }

  /// Executes [action] synchronously within this transaction, aborting the
  /// transaction if [action] throws, and awaits transaction completion.
  Future<void> run(void Function() action) async {
    try {
      action();
    } catch (_) {
      try {
        abort();
      } catch (_) {
        // Keep the original error if aborting fails.
      }
      rethrow;
    }
    await asFuture();
  }
}
