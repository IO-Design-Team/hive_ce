import 'dart:async';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:storage_benchmark/test_model.dart';

/// Operations bound to one open database. Each adapter keeps its native handle.
@immutable
class BenchmarkDatabase<Value, Row> {
  final FutureOr<void> Function(List<Value> values) _addAll;
  final FutureOr<void> Function()? _flush;
  final FutureOr<List<Row>> Function() readAll;
  final FutureOr<void> Function() close;

  const BenchmarkDatabase({
    required FutureOr<void> Function(List<Value> values) addAll,
    FutureOr<void> Function()? flush,
    required this.readAll,
    required this.close,
  }) : _addAll = addAll,
       _flush = flush;

  Future<void> writeBatch(List<Value> values) async {
    await _addAll(values);
    await flush();
  }

  FutureOr<void> flush() => _flush?.call();
}

@immutable
class RecordDatabase extends BenchmarkDatabase<TestModel, Object?> {
  final FutureOr<void> Function(TestModel value) put;
  final FutureOr<TestModel?> Function(String key) get;

  /// Reads keys for lazy boxes and values for other databases.
  final FutureOr<List<Object?>> Function() readAfterOpen;
  final FutureOr<void> Function(List<String> keys)? deleteAll;
  final FutureOr<void> Function()? compact;

  const RecordDatabase({
    required this.put,
    required this.get,
    required this.readAfterOpen,
    this.deleteAll,
    this.compact,
    required FutureOr<void> Function(List<TestModel> values) putAll,
    super.flush,
    required super.readAll,
    required super.close,
  }) : super(addAll: putAll);
}

typedef OpenLargeDatabase =
    Future<BenchmarkDatabase<Uint8List, Uint8List>> Function(String directory);

/// Defines how to open a binary fixture in the supplied directory.
OpenLargeDatabase largeDatabase<Handle>({
  required FutureOr<Handle> Function(String directory) open,
  required FutureOr<void> Function(Handle db, List<Uint8List> values) addAll,
  FutureOr<void> Function(Handle db)? flush,
  required FutureOr<List<Uint8List>> Function(Handle db) readAll,
  required FutureOr<void> Function(Handle db) close,
}) => (directory) async {
  final db = await open(directory);
  return BenchmarkDatabase(
    addAll: (values) => addAll(db, values),
    flush: flush == null ? null : () => flush(db),
    readAll: () => readAll(db),
    close: () => close(db),
  );
};

@immutable
class Target {
  final String name;
  final FutureOr<void> Function()? initialize;
  final FutureOr<void> Function()? close;
  final Future<RecordDatabase> Function(
    String directory, {
    bool disableAutoCompaction,
  })
  open;
  final Future<RecordDatabase> Function(String directory)? openEncrypted;
  final bool supportsCompaction;
  final OpenLargeDatabase openLarge;

  const Target._(
    this.name,
    this.open,
    this.openEncrypted,
    this.supportsCompaction,
    this.openLarge, {
    this.initialize,
    this.close,
  });

  Target withLifecycle({
    FutureOr<void> Function()? initialize,
    FutureOr<void> Function()? close,
  }) => Target._(
    name,
    open,
    openEncrypted,
    supportsCompaction,
    openLarge,
    initialize: initialize ?? this.initialize,
    close: close ?? this.close,
  );

  static Target create<Handle>({
    required String name,
    required OpenLargeDatabase openLarge,
    FutureOr<void> Function()? initialize,
    FutureOr<void> Function()? closeEngine,
    required FutureOr<Handle> Function(
      String directory, {
      bool disableAutoCompaction,
    })
    open,
    FutureOr<Handle> Function(String directory)? openEncrypted,
    required FutureOr<void> Function(Handle db, TestModel value) put,
    required FutureOr<void> Function(Handle db, List<TestModel> values) putAll,
    FutureOr<void> Function(Handle db)? flush,
    required FutureOr<TestModel?> Function(Handle db, String key) get,
    required FutureOr<List<Object?>> Function(Handle db) readAll,
    FutureOr<List<Object?>> Function(Handle db)? readKeys,
    FutureOr<void> Function(Handle db, List<String> keys)? deleteAll,
    FutureOr<void> Function(Handle db)? compact,
    required FutureOr<void> Function(Handle db) close,
  }) {
    RecordDatabase wrap(Handle db) => RecordDatabase(
      put: (value) => put(db, value),
      putAll: (values) => putAll(db, values),
      flush: flush == null ? null : () => flush(db),
      get: (key) => get(db, key),
      readAll: () => readAll(db),
      readAfterOpen: () => (readKeys ?? readAll)(db),
      deleteAll: deleteAll == null ? null : (keys) => deleteAll(db, keys),
      compact: compact == null ? null : () => compact(db),
      close: () => close(db),
    );

    return Target._(
      name,
      (directory, {disableAutoCompaction = false}) async => wrap(
        await open(directory, disableAutoCompaction: disableAutoCompaction),
      ),
      openEncrypted == null
          ? null
          : (directory) async => wrap(await openEncrypted(directory)),
      compact != null && deleteAll != null,
      openLarge,
      initialize: initialize,
      close: closeEngine,
    );
  }
}
