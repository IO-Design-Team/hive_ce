## NEXT

- Speeds up box indexing with an order-64 B+ tree
- Speeds up `IsolatedHive` reads and watch events by detaching oversized backing buffers and packing bulk reads into a single `TransferableTypedData`
- Speeds up `IsolatedHive` batch and large writes by packing batch values into a single buffer and using selective `TransferableTypedData`
- Speeds up web batch writes (`StorageBackendJs.writeFrames()`) and `CollectionBox.deleteAll()` by batching IndexedDB operations in a single transaction and fixing O(N²) cached key removal
- Speeds up encrypted and `IsolatedHive` writes and reduces memory usage by reusing a bounded `BinaryWriterImpl` via `ReusableBinaryWriter`
- Speeds up box compaction writes by reusing a fixed buffer in `BufferedFileWriter`
- Speeds up type adapter lookup with an O(1) `Type` map in `TypeRegistryImpl`
- Reduces memory usage and speeds up UTF-8 string decoding by reading buffer ranges directly in `BinaryReaderImpl`
- Speeds up web `CollectionBox.getAllValues()` by issuing bulk `getAllKeys` and `getAll` requests
- Speeds up `Map` serialization by iterating `map.entries` instead of looking up each key
- Speeds up binary serialization by eliminating per-write closure allocations in `BinaryWriterImpl`
- Speeds up box compaction and cuts memory usage by seeking past deleted gaps instead of buffering them
- Speeds up `Set` serialization by writing sets directly without intermediate `.toList()` copies
- Speeds up `CollectionBox.clear()` on VM by delegating directly to `box.clear()`
- Updates `isolate_channel` to `0.6.3`

## 2.24.0

- Adds support for CRC32 acceleration

## 2.23.3

- Adds query benchmarks, indexes the queried field in sqflite, drift, and ObjectBox, and refreshes the benchmark results

## 2.23.2

- Adds database size and speed benchmarks comparing Hive CE with sqflite, drift, sembast, and ObjectBox

## 2.23.1

- Speeds up encryption and decryption of encrypted boxes by about 2x
- Halves memory allocated by individual `put` calls on encrypted boxes
- Adds a memory usage benchmark comparing Hive CE with other databases

## 2.23.0

- Speeds up opening boxes, especially large lazy boxes (by [@jonasbernardo](https://github.com/jonasbernardo) in [#357](https://github.com/IO-Design-Team/hive_ce/pull/357))
- Speeds up writing to large boxes and encrypted boxes
- Speeds up `IsolatedHive` writes and lazy reads
- Fixes excessive memory usage and slow writes in `IsolatedHive`
- Fixes `IsolatedBox.watch` delivering duplicate events after a listener cancels
- Updates `isolate_channel` to `0.6.2`

## 2.22.0

- Adds `Hive.flush()` and `IsolatedHive.flush()` to flush every open box

## 2.21.0

- `DateTime` and `Duration` now preserve microseconds (by [@LahaLuhem](https://github.com/LahaLuhem) in [#340](https://github.com/IO-Design-Team/hive_ce/issues/340))
- Fixes `List<double>`, `List<bool>`, and `List<String>` reading back as `List<Object?>` on web (by [@LahaLuhem](https://github.com/LahaLuhem) in [#342](https://github.com/IO-Design-Team/hive_ce/issues/342))
- Fixes encoded values not being decoded when reading web boxes in browsers without `IDBObjectStore.getAll`

## 2.20.2

- Fixes `deleteBoxFromDisk` throwing `PathNotFoundException` after a failed `openBox` (by [@lucasiturbide](https://github.com/lucasiturbide) in [#338](https://github.com/IO-Design-Team/hive_ce/issues/338))

## 2.20.1

- Fixes a race where retrying a failed `openBox` could drop the in-flight open (by [@LahaLuhem](https://github.com/LahaLuhem) in [#320](https://github.com/IO-Design-Team/hive_ce/pull/320))
- Opening a box with the wrong cipher now throws instead of wiping the box during crash recovery (by [@LahaLuhem](https://github.com/LahaLuhem) in [#330](https://github.com/IO-Design-Team/hive_ce/pull/330))

## 2.20.0

- IsolatedHive compaction now uses `IsolatedCompactionStrategy`

## 2.19.3

- IsolatedHive: Handles stale send ports on hot restart

## 2.19.2

- Updates `isolate_channel` to `0.6.0`

## 2.19.1

- Updates `isolate_channel` to `0.4.0`

## 2.19.0

- Adds box search to the inspector (by [@ElNgatia](https://github.com/ElNgatia) in [#280](https://github.com/IO-Design-Team/hive_ce/pull/280))

## 2.18.0

- Fixes an issue with IsolatedHive encryption
- Automatically disables the unsafe isolate warning when running in a test

## 2.17.0

- Fixes WASM int decoding (by [@flrnsbt](https://github.com/flrnsbt) in [#262](https://github.com/IO-Design-Team/hive_ce/pull/262))
- Adds nested primitive support to `CollectionBox`
- Adds more options to the logger to ignore specific warnings

## 2.16.0

- Implements a proper logging system
- Adds `hive_ce.dart` to make the publish action happy

## 2.15.1

- Moves most of the documentation to the new [documentation site](https://docs.hive.isar.community)

## 2.15.0

- Adds `ignoredFields` parameter to `AdapterSpec` for excluding specific fields from type adapter generation (by [@rezam92](https://github.com/rezam92) in [#229](https://github.com/IO-Design-Team/hive_ce/pull/229))

## 2.14.0

- Adds the ability to override type adapters by type (by [@sportismygame](https://github.com/sportismygame) in [#217](https://github.com/IO-Design-Team/hive_ce/pull/217))
- Fixes some `Future` handling issues

## 2.13.3

- Adds copy to clipboard functionality to the inspector

## 2.13.2

- Removes the print statement from the inspector

## 2.13.1

- Fixes the first column header not showing in the inspector

## 2.13.0

- Adds the Hive CE Inspector DevTools extension

## 2.12.0

- Notify with the value of a deleted frame instead of `null`
- Improves adapter of same type warning

## 2.11.4

- Handles exception thrown during compaction on some platforms
- Updates documentation for `IsolatedHive`

## 2.11.3

- Prints warning when writing integers greater than 2^53

## 2.11.2

- Fixes web compatibility check
- Fixes `deleteFromDisk` not completing on web

## 2.11.1

- Allows boxes of primitive iterables

## 2.11.0

- Isolate support through `IsolatedHive`
- Warning messages for potentially unsafe isolate usage
- Updates suggested placement of `GenerateAdapters` annotation
- Fixes custom objects in `BoxCollection`. Custom objects must now be json serializable.
- Adds much more information to the unknown typeId error message
- Supports `freezed` default values
- Enforces that boxes of type `Map` _must_ be `Map<dynamic, dynamic>`
- Enforces that boxes of type `Iterable` _must_ be `Iterable<dynamic>`
- Adds `reservedTypeIds` to `GenerateAdapters` annotation

## 2.10.1

- Fixes `HiveObject` disposal in lazy boxes

## 2.10.0

- Raises the maximum type ID from 223 to 65439

## 2.9.0

- Prints a warning when writing `int` or `List<int>` types in a WASM environment
- Only emits print statements when assertions are enabled (aka debug mode)

## 2.8.0+3

- Updates the commit hash for the transitive Hive dependencies workaround

## 2.8.0+2

- Adds workaround for transitive Hive dependencies to README

## 2.8.0+1

- Adds tutorial link to README

## 2.8.0

- Adds `GenerateAdapters` annotation and relevant documentation

## 2.7.0+1

- Adds a storage benchmark to compare Hive CE with Hive v4

## 2.7.0

- No longer reinitializes `Hive` when opening a `BoxCollection`

## 2.6.0

- Adds `TargetKind.parameter` to `HiveField` to support `freezed`

## 2.5.0+2

- Adds documentation for adding new fields (@vizakenjack)
- Updates README badges

## 2.5.0+1

- Documentation updates for `HiveField` in support of `hive_ce_generator` changes

## 2.5.0

- Adds `Target` annotations to `HiveField` and `HiveType` to prevent invalid usage
- Bumps `analyzer` to `^6.5.0` to deal with deprecations
- Bumps `meta` to `^1.14.0` for `TargetKind.enumValue`

## 2.4.4

- Loosens constraint on `web`

## 2.4.3

- Loosens constraint on `meta`

## 2.4.2

- Only shows the adapter with same type warning if the adapters have different type ids

## 2.4.1

- Upgrades `package:web` to `1.0.0`

## 2.4.0+1

- Adds a guide to migrate from `hive`
- Adds documentation for the new `HiveRegistrar` extension created by `hive_ce_generator`

## 2.4.0

- Adds support for Sets
- Adds a built in `DurationAdapter`
- Adds a warning if attempting to register multiple adapters for the same type

## 2.3.0

- The first release of Hive Community Edition
- Supports Flutter web WASM compilation
- Fixes analysis issues
