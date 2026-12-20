import 'package:built_collection/built_collection.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:hive_ce/hive_ce.dart';

// Hive decodes fresh collections, so lockUnsafe can reuse their storage.
class IListConverter<T> implements HiveConverter<IList<T>, List<T>> {
  const IListConverter();

  @override
  IList<T> fromHive(List<T> value) => value.lockUnsafe;

  @override
  List<T> toHive(IList<T> value) => value.unlockView;
}

class ISetConverter<T> implements HiveConverter<ISet<T>, Set<T>> {
  const ISetConverter();

  @override
  ISet<T> fromHive(Set<T> value) => value.lockUnsafe;

  @override
  Set<T> toHive(ISet<T> value) => value.unlockView;
}

class IMapConverter<K, V> implements HiveConverter<IMap<K, V>, Map<K, V>> {
  const IMapConverter();

  @override
  IMap<K, V> fromHive(Map<K, V> value) => value.lockUnsafe;

  @override
  Map<K, V> toHive(IMap<K, V> value) => value.unlockView;
}

class BuiltListConverter<T> implements HiveConverter<BuiltList<T>, List<T>> {
  const BuiltListConverter();

  @override
  BuiltList<T> fromHive(List<T> value) => value.build();

  @override
  List<T> toHive(BuiltList<T> value) => value.asList();
}

class BuiltSetConverter<T> implements HiveConverter<BuiltSet<T>, Set<T>> {
  const BuiltSetConverter();

  @override
  BuiltSet<T> fromHive(Set<T> value) => value.build();

  @override
  Set<T> toHive(BuiltSet<T> value) => value.asSet();
}

class BuiltMapConverter<K, V>
    implements HiveConverter<BuiltMap<K, V>, Map<K, V>> {
  const BuiltMapConverter();

  @override
  BuiltMap<K, V> fromHive(Map<K, V> value) => value.build();

  @override
  Map<K, V> toHive(BuiltMap<K, V> value) => value.asMap();
}
