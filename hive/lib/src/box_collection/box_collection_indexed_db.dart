import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/box_collection/box_collection_stub.dart'
    as implementation;
import 'package:web/web.dart';

/// represents a [BoxCollection] for raw use with indexed DB
class BoxCollection implements implementation.BoxCollection {
  final IDBDatabase _db;
  @override
  final Set<String> boxNames;

  /// TODO: Document this!
  BoxCollection(this._db, this.boxNames);

  /// TODO: Document this!
  static Future<BoxCollection> open(
    String name,
    Set<String> boxNames, {
    String? path,
    HiveCipher? key,
  }) async {
    final request = window.self.indexedDB.open(name, 1);
    request.onupgradeneeded = (IDBVersionChangeEvent event) {
      final db = (event.target as IDBOpenDBRequest).result as IDBDatabase;
      for (final name in boxNames) {
        db.createObjectStore(
          name,
          IDBObjectStoreParameters(autoIncrement: true),
        );
      }
    }.toJS;
    final db = await request.asFuture<IDBDatabase>();
    return BoxCollection(db, boxNames);
  }

  @override
  String get name => _db.name;

  @override
  Future<CollectionBox<V>> openBox<V>(
    String name, {
    bool preload = false,
    implementation.CollectionBox<V> Function(String, BoxCollection)? boxCreator,
    V Function(Map<String, dynamic>)? fromJson,
  }) async {
    if (!boxNames.contains(name)) {
      throw Exception(
        'Box with name $name is not in the known box names of this collection.',
      );
    }
    final i = _openBoxes.indexWhere((box) => box.name == name);
    if (i != -1) {
      return _openBoxes[i] as CollectionBox<V>;
    }
    final box = boxCreator?.call(name, this) as CollectionBox<V>? ??
        CollectionBox<V>(name, this, fromJson);
    if (preload) {
      box._cache.addAll(await box.getAllValues());
    }
    _openBoxes.add(box);
    return box;
  }

  final List<CollectionBox> _openBoxes = [];

  List<void Function(IDBTransaction txn)>? _txnCache;

  @override
  Future<void> transaction(
    Future<void> Function() action, {
    List<String>? boxNames,
    bool readOnly = false,
  }) async {
    if (_txnCache != null) {
      await action();
      return;
    }
    final cache = <void Function(IDBTransaction txn)>[];
    _txnCache = cache;
    try {
      await action();
    } finally {
      _txnCache = null;
    }
    if (cache.isEmpty) return;
    final storeNames = (boxNames ?? this.boxNames).map((e) => e.toJS).toList();
    final txn = _db.transaction(
      storeNames.toJS,
      readOnly ? 'readonly' : 'readwrite',
    );
    await txn.run(() {
      for (final fun in cache) {
        fun(txn);
      }
    });
  }

  @override
  void close() => _db.close();

  @override
  Future<void> deleteFromDisk() async {
    for (final box in _openBoxes) {
      box._cache.clear();
      box._cachedKeys = null;
    }
    _openBoxes.clear();
    _db.close();
    window.self.indexedDB.deleteDatabase(_db.name);
  }
}

/// TODO: Document this!
class CollectionBox<V> implements implementation.CollectionBox<V> {
  @override
  final String name;
  @override
  final BoxCollection boxCollection;
  @override
  final V Function(Map<String, dynamic>)? fromJson;

  final Map<String, V?> _cache = {};
  Set<String>? _cachedKeys;

  /// TODO: Document this!
  CollectionBox(this.name, this.boxCollection, this.fromJson);

  @override
  Future<List<String>> getAllKeys([IDBTransaction? txn]) async {
    final cachedKey = _cachedKeys;
    if (cachedKey != null) return cachedKey.toList();
    txn ??= boxCollection._db.transaction(name.toJS, 'readonly');
    final store = txn.objectStore(name);
    final result = await store.getAllKeys(null).asFuture<JSArray>();
    final keys =
        List<String>.from(result.toDart.cast<JSString>().map((e) => e.toDart));
    _cachedKeys = keys.toSet();
    return keys;
  }

  @override
  Future<Map<String, V>> getAllValues([IDBTransaction? txn]) async {
    txn ??= boxCollection._db.transaction(name.toJS, 'readonly');
    final store = txn.objectStore(name);
    final map = <String, V>{};
    if (store.has('getAllKeys') && store.has('getAll')) {
      final keysFuture = store.getAllKeys(null).asFuture<JSArray>();
      final valuesFuture = store.getAll(null).asFuture<JSArray>();
      final results = await Future.wait([keysFuture, valuesFuture]);
      final keys = results[0].toDart;
      final values = results[1].toDart;
      for (var i = 0; i < keys.length; i++) {
        map[(keys[i] as JSString).toDart] = _decodeValue(values[i]) as V;
      }
      return map;
    }

    await for (final entry in store.iterate()) {
      map[(entry.key as JSString).toDart] = _decodeValue(entry.value) as V;
    }
    return map;
  }

  @override
  Future<V?> get(String key, [IDBTransaction? txn]) async {
    if (_cache.containsKey(key)) return _cache[key];
    txn ??= boxCollection._db.transaction(name.toJS, 'readonly');
    final store = txn.objectStore(name);
    final val = _decodeValue(await store.get(key.toJS).asFuture());
    return _cache[key] = val as V?;
  }

  @override
  Future<List<V?>> getAll(List<String> keys, [IDBTransaction? txn]) async {
    if (!keys.any((key) => !_cache.containsKey(key))) {
      return keys.map((key) => _cache[key]).toList();
    }
    txn ??= boxCollection._db.transaction(name.toJS, 'readonly');
    final store = txn.objectStore(name);
    final list = await Future.wait(
      keys.map((e) async => _decodeValue(await store.get(e.toJS).asFuture())),
    );
    for (var i = 0; i < keys.length; i++) {
      _cache[keys[i]] = list[i] as V?;
    }
    return list.cast<V?>();
  }

  Object? _decodeValue(JSAny? val) {
    if (val == null) return null;
    final value = val.dartify();
    if (fromJson != null) {
      return fromJson?.call((value as Map).cast<String, dynamic>());
    }
    return value;
  }

  JSAny? _encodeValue(V val) {
    if (_isPrimitive(val)) {
      return val.jsify();
    }
    if (fromJson == null) {
      throw HiveError(
        'Non-primitive CollectionBoxes must be provided a fromJson converter',
      );
    }
    try {
      return (jsonDecode(jsonEncode(val)) as Map).jsify();
    } catch (_) {
      throw HiveError(
        'Failed to convert type $V to JSON. Non-primitive types must implement a toJson method to be stored in a CollectionBox.',
      );
    }
  }

  Future<void> _write(
    IDBTransaction? txn,
    void Function(IDBObjectStore store) action,
    void Function() updateCache,
  ) async {
    final txnCache = boxCollection._txnCache;
    if (txnCache != null) {
      txnCache.add((txn) => action(txn.objectStore(name)));
      updateCache();
      return;
    }

    txn ??= boxCollection._db.transaction(name.toJS, 'readwrite');
    final store = txn.objectStore(name);
    await txn.run(() => action(store));
    updateCache();
  }

  @override
  Future<void> put(String key, V val, [Object? transaction]) async {
    final txn = (transaction as JSAny?).isA<IDBTransaction>()
        ? transaction as IDBTransaction
        : null;
    if (val == null) {
      await delete(key, txn);
      return;
    }

    final value = _encodeValue(val);
    await _write(
      txn,
      (store) => store.put(value, key.toJS),
      () {
        _cache[key] = val;
        _cachedKeys?.add(key);
      },
    );
  }

  bool _isPrimitive(Object? val) {
    return val == null ||
        val is num ||
        val is bool ||
        val is String ||
        (val is Iterable && val.every(_isPrimitive)) ||
        (val is Map &&
            val.entries.every(
              (entry) => _isPrimitive(entry.key) && _isPrimitive(entry.value),
            ));
  }

  @override
  Future<void> delete(String key, [IDBTransaction? txn]) => _write(
        txn,
        (store) => store.delete(key.toJS),
        () {
          _cache[key] = null;
          _cachedKeys?.remove(key);
        },
      );

  @override
  Future<void> deleteAll(List<String> keys, [IDBTransaction? txn]) {
    if (keys.isEmpty) return Future.value();

    final keysCopy = List<String>.of(keys);
    return _write(
      txn,
      (store) {
        for (final key in keysCopy) {
          store.delete(key.toJS);
        }
      },
      () {
        for (final key in keysCopy) {
          _cache[key] = null;
        }
        _cachedKeys?.removeAll(keysCopy);
      },
    );
  }

  @override
  Future<void> clear([IDBTransaction? txn]) => _write(
        txn,
        (store) => store.clear(),
        () {
          _cache.clear();
          _cachedKeys = null;
        },
      );

  @override
  Future<void> flush() => Future.value();
}
