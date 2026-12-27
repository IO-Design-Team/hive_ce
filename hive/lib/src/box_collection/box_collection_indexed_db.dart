import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:hive_ce/src/box_collection/box_collection_stub.dart'
    as implementation;
import 'package:web/web.dart';

typedef _TxnAction = Future<void> Function(IDBTransaction txn);

/// represents a [BoxCollection] for raw use with indexed DB
class BoxCollection implements implementation.BoxCollection {
  final IDBDatabase _db;
  @override
  final Set<String> boxNames;

  /// Creates a [BoxCollection] backed by an IndexedDB database
  BoxCollection(this._db, this.boxNames);

  /// Opens a [BoxCollection] backed by IndexedDB
  static Future<BoxCollection> open(
    String name,
    Set<String> boxNames, {
    String? path,
    HiveCipher? key,
  }) async {
    void onUpgrade(IDBVersionChangeEvent event, Iterable<String> stores) {
      final upgradedDb =
          (event.target as IDBOpenDBRequest).result as IDBDatabase;
      for (final boxName in stores) {
        upgradedDb.createObjectStore(
          boxName,
          IDBObjectStoreParameters(autoIncrement: true),
        );
      }
    }

    final request = window.self.indexedDB.open(name);
    request.onupgradeneeded =
        ((IDBVersionChangeEvent event) => onUpgrade(event, boxNames)).toJS;
    var db = await request.asFuture<IDBDatabase>();
    final missingStores = boxNames
        .where((boxName) => !db.objectStoreNames.contains(boxName))
        .toList();
    if (missingStores.isNotEmpty) {
      final nextVersion = db.version + 1;
      db.close();
      final upgradeRequest = window.self.indexedDB.open(name, nextVersion);
      upgradeRequest.onupgradeneeded = ((IDBVersionChangeEvent event) =>
          onUpgrade(event, missingStores)).toJS;
      db = await upgradeRequest.asFuture<IDBDatabase>();
    }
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

  final _txnCacheKey = Object();
  var _activeTransactions = 0;

  List<_TxnAction>? get _txnCache => _activeTransactions == 0
      ? null
      : Zone.current[_txnCacheKey] as List<_TxnAction>?;

  @override
  Future<void> transaction(
    Future<void> Function() action, {
    List<String>? boxNames,
    bool readOnly = false,
  }) async {
    boxNames ??= this.boxNames.toList();
    if (_txnCache != null) {
      await action();
      return;
    }
    final cache = <_TxnAction>[];
    _activeTransactions++;
    try {
      await runZoned(action, zoneValues: {_txnCacheKey: cache});
    } finally {
      _activeTransactions--;
    }
    if (cache.isEmpty) return;
    final txn = _db.transaction(
      boxNames.map((e) => e.toJS).toList().toJS,
      readOnly ? 'readonly' : 'readwrite',
    );
    final completed = txn.asFuture();
    final opFutures = [for (final fun in cache) fun(txn)];
    await Future.wait([completed, ...opFutures]);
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
    await window.self.indexedDB.deleteDatabase(_db.name).asFuture();
  }
}

/// Represents a [Box] inside an IndexedDB-backed [BoxCollection]
class CollectionBox<V> implements implementation.CollectionBox<V> {
  @override
  final String name;
  @override
  final BoxCollection boxCollection;
  @override
  final V Function(Map<String, dynamic>)? fromJson;

  final Map<String, V?> _cache = {};
  Set<String>? _cachedKeys;

  /// Creates a [CollectionBox] backed by IndexedDB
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

  @override
  Future<void> put(String key, V val, [Object? transaction]) async {
    IDBTransaction? txn;
    if ((transaction as JSAny?).isA<IDBTransaction>()) {
      txn = transaction as IDBTransaction;
    }
    if (val == null) {
      return await delete(key, txn);
    }
    final txnCache = boxCollection._txnCache;
    if (txnCache != null) {
      txnCache.add((txn) => put(key, val, txn));
      _cache[key] = val;
      _cachedKeys?.add(key);
      return;
    }

    txn ??= boxCollection._db.transaction(name.toJS, 'readwrite');
    final store = txn.objectStore(name);

    JSAny? value;
    if (_isPrimitive(val)) {
      value = val.jsify();
    } else {
      if (fromJson == null) {
        throw HiveError(
          'Non-primitive CollectionBoxes must be provided a fromJson converter',
        );
      }
      try {
        value = (jsonDecode(jsonEncode(val)) as Map).jsify();
      } catch (_) {
        throw HiveError(
          'Failed to convert type $V to JSON. Non-primitive types must implement a toJson method to be stored in a CollectionBox.',
        );
      }
    }

    await store.put(value, key.toJS).asFuture();
    _cache[key] = val;
    _cachedKeys?.add(key);
    return;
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
  Future<void> delete(String key, [IDBTransaction? txn]) async {
    final txnCache = boxCollection._txnCache;
    if (txnCache != null) {
      txnCache.add((txn) => delete(key, txn));
      _cache[key] = null;
      _cachedKeys?.remove(key);
      return;
    }

    txn ??= boxCollection._db.transaction(name.toJS, 'readwrite');
    final store = txn.objectStore(name);
    await store.delete(key.toJS).asFuture();
    _cache[key] = null;
    _cachedKeys?.remove(key);
    return;
  }

  @override
  Future<void> deleteAll(List<String> keys, [IDBTransaction? txn]) async {
    if (keys.isEmpty) return;

    final txnCache = boxCollection._txnCache;
    if (txnCache != null) {
      txnCache.add((txn) => deleteAll(keys, txn));
      for (final key in keys) {
        _cache[key] = null;
      }
      _cachedKeys?.removeAll(keys);
      return;
    }

    if (txn == null) {
      txn = boxCollection._db.transaction(name.toJS, 'readwrite');
      final store = txn.objectStore(name);
      await txn.run(() {
        for (final key in keys) {
          store.delete(key.toJS);
        }
      });
    } else {
      final store = txn.objectStore(name);
      final requests = [
        for (final key in keys) store.delete(key.toJS).asFuture(),
      ];
      await Future.wait(requests);
    }
    for (final key in keys) {
      _cache[key] = null;
    }
    _cachedKeys?.removeAll(keys);
  }

  @override
  Future<void> clear([IDBTransaction? txn]) async {
    final txnCache = boxCollection._txnCache;
    if (txnCache != null) {
      txnCache.add(clear);
      _cache.clear();
      _cachedKeys = null;
      return;
    }

    txn ??= boxCollection._db.transaction(name.toJS, 'readwrite');
    final store = txn.objectStore(name);
    await store.clear().asFuture();
    _cache.clear();
    _cachedKeys = null;
    return;
  }

  @override
  Future<void> flush() => Future.value();
}
