import 'package:objectbox_storage_benchmark/objectbox.g.dart';
import 'package:objectbox_storage_benchmark/test_entity.dart';
import 'package:storage_benchmark/target.dart';

typedef _ObjectBoxHandle = ({
  Store store,
  Box<TestEntity> box,
  Query<TestEntity> lookupQuery,
});

/// `put` and `putMany` commit to disk before they return, so there is no flush.
final objectBox = Target.create<_ObjectBoxHandle>(
  name: 'ObjectBox',
  openLarge: largeDatabase(
    open: (path) => openStore(directory: path),
    addAll: (store, values) => store.box<LargeValueEntity>().putMany(
      values.map(LargeValueEntity.new).toList(),
    ),
    readAll: (store) => [
      for (final entity in store.box<LargeValueEntity>().getAll()) entity.value,
    ],
    close: (store) => store.close(),
  ),
  open: (directory, {disableAutoCompaction = false}) {
    final store = openStore(directory: directory);
    final box = store.box<TestEntity>();
    return (
      store: store,
      box: box,
      lookupQuery: box.query(TestEntity_.key.equals('')).build(),
    );
  },
  put: (handle, value) => handle.box.put(TestEntity.fromModel(value)),
  putAll: (handle, values) => handle.box.putMany([
    for (final value in values) TestEntity.fromModel(value),
  ]),
  get: (handle, key) {
    handle.lookupQuery.param(TestEntity_.key).value = key;
    return handle.lookupQuery.findUnique()?.toModel();
  },
  readAll: (handle) => [
    for (final entity in handle.box.getAll()) entity.toModel(),
  ],
  close: (handle) {
    handle.lookupQuery.close();
    handle.store.close();
  },
);
