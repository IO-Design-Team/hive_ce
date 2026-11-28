import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart';

Future<T> _eventFuture<T>(
  EventTarget target,
  String resolveEvent,
  String rejectEvent,
  T Function() resolveValue,
  Object Function() rejectError,
) {
  final completer = Completer<T>();
  late final EventListener onResolve;
  late final EventListener onReject;
  void cleanup() {
    target.removeEventListener(resolveEvent, onResolve);
    target.removeEventListener(rejectEvent, onReject);
  }

  onResolve = (Event e) {
    cleanup();
    if (!completer.isCompleted) completer.complete(resolveValue());
  }.toJS;
  onReject = (Event e) {
    cleanup();
    if (!completer.isCompleted) completer.completeError(rejectError());
  }.toJS;
  target.addEventListener(resolveEvent, onResolve);
  target.addEventListener(rejectEvent, onReject);
  return completer.future;
}

/// TODO: Document this!
extension IDBRequestExtension on IDBRequest {
  /// TODO: Document this!
  Future<T> asFuture<T extends JSAny?>() => _eventFuture<T>(
        this,
        'success',
        'error',
        () => result as T,
        () => error ?? StateError('IDBRequest failed without an error'),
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
  Future<void> asFuture() => _eventFuture<void>(
        this,
        'complete',
        'abort',
        () {},
        () => error ?? StateError('IDBTransaction aborted without an error'),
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
