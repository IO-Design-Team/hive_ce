import 'dart:async';
import 'package:hive_ce/hive_ce.dart';

/// A collection of boxes managed together under a shared name
abstract class BoxCollection {
  /// The name of this box collection
  String get name;

  /// The names of the boxes belonging to this collection
  Set<String> get boxNames;

  /// Opens a [BoxCollection] with the given [name] and [boxNames]
  static Future<BoxCollection> open(
    String name,
    Set<String> boxNames, {
    String? path,
    HiveCipher? key,
  }) {
    throw UnimplementedError();
  }

  /// Opens a box named [name] in this collection
  Future<CollectionBox<V>> openBox<V>(
    String name, {
    bool preload = false,
    CollectionBox<V> Function(String, BoxCollection)? boxCreator,
    V Function(Map<String, dynamic>)? fromJson,
  });

  /// Runs [action] inside a transaction over [boxNames]
  Future<void> transaction(
    Future<void> Function() action, {
    List<String>? boxNames,
    bool readOnly = false,
  });

  /// Closes all open boxes in this collection
  void close();

  /// Deletes all boxes in this collection from disk
  Future<void> deleteFromDisk();
}

/// Represents a [Box] being part of a [BoxCollection]
abstract class CollectionBox<V> {
  /// The name of this box
  String get name;

  /// The parent [BoxCollection]
  BoxCollection get boxCollection;

  /// Optional JSON deserializer for non-primitive values
  V Function(Map<String, dynamic>)? get fromJson;

  /// Returns all keys stored in this box
  Future<List<String>> getAllKeys();

  /// Returns all key-value pairs stored in this box
  Future<Map<String, V>> getAllValues();

  /// Returns the value associated with [key], or `null` if missing
  Future<V?> get(String key);

  /// Returns the values associated with [keys] in the same order
  Future<List<V?>> getAll(
    List<String> keys,
  );

  /// Stores [val] under [key], deleting [key] if [val] is `null`
  Future<void> put(String key, V val, [Object? transaction]);

  /// Deletes the entry with [key]
  Future<void> delete(String key);

  /// Deletes all entries matching [keys]
  Future<void> deleteAll(List<String> keys);

  /// Removes all entries from this box
  Future<void> clear();

  /// Flushes pending writes to storage
  Future<void> flush();
}
