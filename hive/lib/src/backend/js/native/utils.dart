import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

extension on EventTarget {
  Future<T> _once<T>(
    String completeEvent,
    String errorEvent, {
    required T Function() onComplete,
    required Object Function() onError,
  }) {
    final completer = Completer<T>();
    late final EventListener completeListener;
    late final EventListener errorListener;

    void cleanup() {
      removeEventListener(completeEvent, completeListener);
      removeEventListener(errorEvent, errorListener);
    }

    completeListener = (Event _) {
      cleanup();
      completer.complete(onComplete());
    }.toJS;
    errorListener = (Event _) {
      cleanup();
      completer.completeError(onError());
    }.toJS;

    addEventListener(completeEvent, completeListener);
    addEventListener(errorEvent, errorListener);
    return completer.future;
  }
}

/// Extensions for [IDBRequest]
extension IDBRequestExtension on IDBRequest {
  /// Returns a [Future] that completes with the request result, or completes
  /// with an error if the request fails.
  Future<T> asFuture<T extends JSAny?>() => _once(
        'success',
        'error',
        onComplete: () => result as T,
        onError: () =>
            error ?? StateError('IDBRequest failed without an error'),
      );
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
  Future<void> asFuture() => _once(
        'complete',
        'abort',
        onComplete: () {},
        onError: () =>
            error ?? StateError('IDBTransaction aborted without an error'),
      );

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
