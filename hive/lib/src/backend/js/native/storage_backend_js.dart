import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/backend/storage_backend.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/keystore.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:meta/meta.dart';
import 'package:web/web.dart';

/// Handles all IndexedDB related tasks
class StorageBackendJs extends StorageBackend {
  static const _bytePrefix = [0x90, 0xA9];

  /// If this is a WASM environment
  @visibleForTesting
  static const isWasm = bool.fromEnvironment('dart.tool.dart2wasm');

  final IDBDatabase _db;
  final HiveCipher? _cipher;
  Future<void> _writeQueue = Future.value();

  /// The IndexedDB object store name for this box
  final String objectStoreName;

  TypeRegistry _registry;

  /// Not part of public API
  StorageBackendJs(
    this._db,
    this._cipher,
    this.objectStoreName, [
    this._registry = TypeRegistryImpl.nullImpl,
  ]);

  @override
  String? get path => null;

  @override
  var supportsCompaction = false;

  bool _isEncoded(Uint8List bytes) {
    return bytes.length >= _bytePrefix.length &&
        bytes[0] == _bytePrefix[0] &&
        bytes[1] == _bytePrefix[1];
  }

  /// Not part of public API
  @visibleForTesting
  JSAny? encodeValue(Frame frame) {
    final value = frame.value;
    if (_cipher == null) {
      if (value == null) {
        return null;
      } else if (value is Uint8List) {
        if (!_isEncoded(value)) {
          // The list may be a view, so copy when it does not span its buffer
          final bytes = value.lengthInBytes == value.buffer.lengthInBytes
              ? value
              : Uint8List.fromList(value);
          return bytes.buffer.toJS;
        }
      } else if (value is double || value is bool || value is String) {
        // Ints and lists need type IDs to survive the round trip through JS
        return value.jsify();
      }
    }

    final frameWriter = BinaryWriterImpl(_registry);
    frameWriter.writeByteList(_bytePrefix, writeLength: false);

    if (_cipher == null) {
      frameWriter.write(value);
    } else {
      frameWriter.writeEncrypted(value, _cipher);
    }

    final bytes = frameWriter.toBytes();
    final sublist = bytes.sublist(0, bytes.length);
    return sublist.buffer.toJS;
  }

  /// Not part of public API
  @visibleForTesting
  Object? decodeValue(JSAny? value) {
    if (value.isA<JSArrayBuffer>()) {
      value as JSArrayBuffer;
      final bytes = Uint8List.view(value.toDart);
      if (_isEncoded(bytes)) {
        final reader = BinaryReaderImpl(bytes, _registry);
        reader.skip(2);
        if (_cipher == null) {
          return reader.read();
        } else {
          return reader.readEncrypted(_cipher);
        }
      } else {
        return bytes;
      }
    } else {
      return value.dartify();
    }
  }

  /// Not part of public API
  @visibleForTesting
  IDBObjectStore getStore(bool write) {
    return _db
        .transaction(objectStoreName.toJS, write ? 'readwrite' : 'readonly')
        .objectStore(objectStoreName);
  }

  Object? _decodeKey(JSAny? key) {
    if (key.isA<JSNumber>()) {
      key as JSNumber;
      return key.toDartInt;
    } else if (key.isA<JSString>()) {
      key as JSString;
      return key.toDart;
    }
    return null;
  }

  /// Not part of public API
  @visibleForTesting
  Future<List<Object>> getKeys({bool cursor = false}) async {
    final store = getStore(false);

    if (store.has('getAllKeys') && !cursor) {
      final result = await store.getAllKeys(null).asFuture<JSArray>();
      return result.toDart.map(_decodeKey).whereType<Object>().toList();
    } else {
      return await store
          .iterate()
          .map((e) => e.key.dartify())
          .where((e) => e is Object)
          .cast<Object>()
          .toList();
    }
  }

  /// Not part of public API
  @visibleForTesting
  Future<Iterable<Object?>> getValues({bool cursor = false}) async {
    final store = getStore(false);

    if (store.has('getAll') && !cursor) {
      final result = await store.getAll(null).asFuture<JSArray>();
      return result.toDart.map(decodeValue);
    } else {
      return await store.iterate().map((e) => decodeValue(e.value)).toList();
    }
  }

  @override
  Future<int> initialize(
    TypeRegistry registry,
    Keystore keystore,
    bool lazy, {
    bool isolated = false,
  }) async {
    _registry = registry;
    if (lazy) {
      final keys = await getKeys();
      for (final key in keys) {
        keystore.insert(Frame.lazy(key), notify: false);
      }
      return 0;
    }

    final store = getStore(false);
    final keysFuture = store.getAllKeys(null).asFuture<JSArray>();
    final valuesFuture = store.getAll(null).asFuture<JSArray>();
    final results = await Future.wait([keysFuture, valuesFuture]);
    final keys = results[0].toDart;
    final values = results[1].toDart;
    for (var i = 0; i < keys.length; i++) {
      final key = _decodeKey(keys[i]);
      if (key != null) {
        keystore.insert(Frame(key, decodeValue(values[i])), notify: false);
      }
    }

    return 0;
  }

  @override
  Future<Object?> readValue(Frame frame, {bool verbatim = false}) async {
    final value = await getStore(false).get(frame.key.jsify()).asFuture();
    return decodeValue(value);
  }

  Future<T> _serializeWrite<T>(Future<T> Function() action) async {
    final prev = _writeQueue;
    final completer = Completer<void>();
    _writeQueue = completer.future;
    await prev;
    try {
      return await action();
    } finally {
      completer.complete();
    }
  }

  @override
  Future<void> writeFrames(List<Frame> frames, {bool verbatim = false}) {
    if (frames.isEmpty) return Future.value();

    return _serializeWrite(() async {
      final store = getStore(true);
      await store.transaction.run(() {
        for (final frame in frames) {
          if (frame.deleted) {
            store.delete(frame.key.jsify());
          } else {
            store.put(encodeValue(frame), frame.key.jsify());
          }
        }
      });
    });
  }

  @override
  Future<List<Frame>> compact(Iterable<Frame> frames) {
    throw UnsupportedError('Not supported');
  }

  @override
  Future<void> clear() {
    return _serializeWrite(() {
      final store = getStore(true);
      // External JS interop members cannot be torn off.
      // ignore: unnecessary_lambdas
      return store.transaction.run(() => store.clear());
    });
  }

  @override
  Future<void> close() async {
    await _writeQueue;
    _db.close();
  }

  @override
  Future<void> deleteFromDisk() async {
    await _writeQueue;
    final indexDB = window.self.indexedDB;
    final dbName = _db.name;
    final storeCount = _db.objectStoreNames.length;
    final nextVersion = _db.version + 1;

    Logger.d('Delete $dbName // $objectStoreName from disk');

    _db.close();

    // directly deleting the entire DB if a non-collection Box
    if (storeCount <= 1) {
      await indexDB.deleteDatabase(dbName).asFuture();
    } else {
      final request = indexDB.open(dbName, nextVersion);
      request.onupgradeneeded = (IDBVersionChangeEvent e) {
        final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
        if (db.objectStoreNames.contains(objectStoreName)) {
          db.deleteObjectStore(objectStoreName);
        }
      }.toJS;
      final db = await request.asFuture<IDBDatabase>();
      final isEmpty = db.objectStoreNames.length == 0;
      db.close();
      if (isEmpty) {
        await indexDB.deleteDatabase(dbName).asFuture();
      }
    }
  }

  @override
  Future<void> flush() => _writeQueue;
}
