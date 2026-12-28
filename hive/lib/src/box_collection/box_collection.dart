import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/backend/vm/backend_manager.dart';

import 'package:hive_ce/src/box_collection/box_collection_stub.dart'
    as implementation;
import 'package:hive_ce/src/hive_impl.dart';

/// A collection of boxes managed together under a shared name
class BoxCollection implements implementation.BoxCollection {
  @override
  final String name;
  @override
  final Set<String> boxNames;
  HiveCipher? _cipher;

  /// Creates a [BoxCollection] with the given [name] and [boxNames]
  BoxCollection(this.name, this.boxNames);

  late Box<String> _badKeyBox;

  /// Opens a [BoxCollection] with the given [name] and [boxNames]
  static Future<BoxCollection> open(
    String name,
    Set<String> boxNames, {
    String? path,
    HiveCipher? key,
  }) async {
    // This is internal access
    // ignore: invalid_use_of_visible_for_testing_member
    if ((Hive as HiveImpl).homePath == null) {
      Hive.init(path ?? './');
    }
    final collection = BoxCollection(name, boxNames);
    if (key != null) {
      collection._cipher = key;
    }
    collection._badKeyBox = await Hive.openBox<String>('${name}_bad_keys');

    return collection;
  }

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
    final boxIdentifier = '${this.name}_$name';
    final i = _openBoxes.indexWhere((box) => box.name == boxIdentifier);
    if (i != -1) {
      return _openBoxes[i] as CollectionBox<V>;
    }
    final box = boxCreator?.call(boxIdentifier, this) as CollectionBox<V>? ??
        CollectionBox<V>(boxIdentifier, this);
    if (preload) {
      box._cachedBox = await Hive.openBox(
        box.name,
        encryptionCipher: _cipher,
        collection: name,
      );
    }
    _openBoxes.add(box);
    return box;
  }

  final List<CollectionBox> _openBoxes = [];

  @override
  Future<void> transaction(
    Future<void> Function() action, {
    List<String>? boxNames,
    bool readOnly = false,
  }) async {
    await runZoned(() async {
      final boxNames =
          CollectionBox.transactionBoxes[Zone.current] = <String>{};
      try {
        await action();
      } finally {
        final flushFutures = <Future<void>>[];
        for (final boxName in boxNames) {
          final i = _openBoxes.indexWhere((box) => box.name == boxName);
          if (i != -1) {
            flushFutures.add(_openBoxes[i].flush());
          }
        }
        await Future.wait(flushFutures);
        CollectionBox.transactionBoxes.remove(Zone.current);
      }
    });
  }

  @override
  void close() {
    for (final box in _openBoxes) {
      box._cachedBox?.close();
    }
    _badKeyBox.close();
  }

  @override
  Future<void> deleteFromDisk() async {
    final hive = Hive as HiveImpl;
    final manager = BackendManager();
    final home = File(_badKeyBox.path!).parent.path;
    final members = {for (final box in _openBoxes) box.name: box._cachedBox};

    // The global registry is keyed by name alone. Only close a matching file.
    Future<void> remove(String id, String? directory) => manager.deleteBox(
          id.toLowerCase(),
          home,
          directory,
          openBox: hive.getBoxWithoutCheckInternal(id),
        );

    Future<void> removeMember(String boxName) async {
      final id = '${name}_$boxName';
      // Preloaded members use the member directory. After a restart, prefer
      // the regular layout if it exists. Never delete both locations.
      final lazy = members[id]?.lazy ??
          await manager.boxExists(id.toLowerCase(), home, name);
      await remove(id, lazy ? name : boxName);
    }

    await Future.wait([
      for (final boxName in boxNames) removeMember(boxName),
      remove('${name}_bad_keys', null),
    ]);
    _openBoxes.clear();
  }
}

/// represents a [Box] being part of a [BoxCollection]
class CollectionBox<V> implements implementation.CollectionBox<V> {
  @override
  final String name;
  @override
  final BoxCollection boxCollection;
  @override
  final V Function(Map<String, dynamic>)? fromJson = null;

  /// Active transaction boxes tracked per [Zone]
  static final transactionBoxes = <Zone, Set<String>>{};

  BoxBase? _cachedBox;

  Future<BoxBase> _getBox() async {
    return _cachedBox ??= await Hive.openLazyBox<V>(
      name,
      encryptionCipher: boxCollection._cipher,
      collection: boxCollection.name,
    );
  }

  /// Creates a [CollectionBox] belonging to [boxCollection]
  CollectionBox(this.name, this.boxCollection);

  String _fromHiveKey(String key) {
    if (key.startsWith(_badKeyPrefix)) {
      key = boxCollection._badKeyBox.get(key) ?? key;
    }
    return Uri.decodeComponent(key);
  }

  @override
  Future<List<String>> getAllKeys() async {
    final box = await _getBox();
    return box.keys.cast<String>().map(_fromHiveKey).toList();
  }

  @override
  Future<Map<String, V>> getAllValues() async {
    final box = await _getBox();
    final keys = box.keys.toList();
    if (box is LazyBox) {
      final values = await Future.wait(keys.map(box.get));
      return {
        for (var i = 0; i < values.length; i++)
          _fromHiveKey(keys[i] as String): values[i] as V,
      };
    }
    return (box as Box)
        .toMap()
        .map((k, v) => MapEntry(_fromHiveKey(k.toString()), v as V));
  }

  @override
  Future<V?> get(String key) async {
    key = _toHiveKey(key);
    final box = await _getBox();
    if (box is LazyBox) return await box.get(key) as V?;
    return (box as Box).get(key) as V?;
  }

  @override
  Future<List<V?>> getAll(
    List<String> keys,
  ) async {
    final box = await _getBox();
    final values = <V?>[];
    for (var key in keys) {
      key = _toHiveKey(key);
      if (box is LazyBox) {
        values.add(await box.get(key) as V?);
      } else {
        values.add((box as Box).get(key) as V?);
      }
    }
    return values;
  }

  @override
  Future<void> put(String key, V val, [Object? transaction]) async {
    if (val == null) {
      return await delete(key);
    }
    final box = await _getBox();
    await box.put(_toHiveKey(key), val);
    await _flushOrMark();
  }

  @override
  Future<void> delete(String key) async {
    final box = await _getBox();
    await box.delete(_toHiveKey(key));
    await _flushOrMark();
  }

  @override
  Future<void> deleteAll(List<String> keys) async {
    final hiveKeys = keys.map(_toHiveKey);
    final box = await _getBox();
    await box.deleteAll(hiveKeys);
    await _flushOrMark();
  }

  @override
  Future<void> clear() async {
    final box = await _getBox();
    await box.deleteAll(box.keys);
    await _flushOrMark();
  }

  @override
  Future<void> flush() async {
    final box = await _getBox();
    // we do *not* await the flushing here. That makes it so that we can execute
    // other stuff while the flushing is still in progress. Fortunately, hive has
    // a proper read / write queue, meaning that if we do actually want to write
    // something again, it'll wait until the flush is completed.
    // The box and its file can be closed while a write is pending.
    if (box.isOpen) unawaited(box.flush());
  }

  Future<void> _flushOrMark() async {
    final boxNames = _getTransactionBoxes();
    if (boxNames == null) {
      await flush();
    } else {
      boxNames.add(name);
    }
  }

  Set<String>? _getTransactionBoxes([Zone? testZone]) {
    testZone ??= Zone.current;
    if (testZone == Zone.root) {
      return null;
    }
    return transactionBoxes[testZone] ?? _getTransactionBoxes(testZone.parent);
  }

  static const _maxKeyLength = 255;
  static const _badKeyPrefix = '_bad_key_';

  String _calcHashKey(String encodedKey) =>
      _badKeyPrefix + sha256.convert(utf8.encode(encodedKey)).toString();

  String _toHiveKey(String key) {
    final encodedKey = key.split('|').map(Uri.encodeComponent).join('|');
    if (encodedKey.length >= _maxKeyLength) {
      final hashKey = _calcHashKey(encodedKey);
      boxCollection._badKeyBox.put(hashKey, encodedKey);
      return hashKey;
    }
    return encodedKey;
  }
}
