## 2.28.2

- Propagates `HiveLogger` warning flags and log level to the `IsolatedHive` worker isolate on initialization
- Deduplicates CRC recompute warnings to log once per isolate
- Updates documentation link in unknown-type error message

## 2.28.1

- Fixes `Hive.openBox` failing when an overwritten or deleted frame cannot be decoded
- Fixes VM compaction failing on transient Windows file locks by retrying the rename, and skips unsafe cross-device compaction on Windows

## 2.28.0

- Adds support for native secure random IV acceleration via `installAes256CbcAccelerator` and `SecureRandomBytesAccelerator`
- Speeds up encrypted writes with batched IV generation and speeds up opening web boxes
- Fixes partial write recovery and concurrent compaction cleanup on VM
- Fixes IndexedDB store deletion, write ordering, and `BoxCollection` schema upgrades and concurrent transactions on web
- Fixes VM `BoxCollection` box caching and `bad_keys` decoding
- Fixes `IsolatedHive` box cleanup on close and delete, and fixes `HiveConnect` release-mode guards and event handling
- Fixes pure-Dart AES-256-CBC ciphertext length and padding validation to match native accelerators
- Improves the Hive CE DevTools inspector with faster schema discovery, live box status updates, a Refresh button, `Map` drill-down, better schema-drift handling, and `TimeOfDay`/`Uint8List` formatting
- Updates README benchmark charts

## 2.27.0

- Adds support for AES-256-CBC acceleration via `installAes256CbcAccelerator` and `Aes256CbcAccelerator`
- Fixes `HiveAesCipher.encrypt` and `HiveAesCipher.decrypt` ignoring non-zero `inpOff` and `outOff` offsets
- Speeds up concurrent VM writes by coalescing queued writes and reusing binary write buffers
- Speeds up sequential VM lazy reads and box compaction, including synchronous file I/O in `IsolatedHive`
- Updates README benchmark charts and API deprecation comments

## 2.26.7

- Polishes Hive CE Inspector UI branding with the Hive CE logo, loading and empty states, and amber search highlights
- Updates pub.dev metadata, README, benchmark charts, screenshots, and library-level API documentation

## 2.26.6

- Fixes pending writes, clears, and flushes failing when a box or `BoxCollection` is closed (by [@hasntezcan](https://github.com/hasntezcan) in [#482](https://github.com/IO-Design-Team/hive_ce/pull/482))

## 2.26.5

- Fixes `BoxCollection.transaction()` on web resolving before the IndexedDB transaction completes or leaving its write cache stuck when `action()` throws
- Fixes `BoxCollection.deleteFromDisk()` on web resolving before IndexedDB database deletion completes
- Fixes `deleteFromDisk()` leaving deleted boxes registered with Hive Connect
- Improves API documentation and fixes the adapter generation link in unknown-type errors

## 2.26.4

- Speeds up string serialization and key indexing while reducing write memory usage
- Fixes `StorageBackendJs.clear()` resolving before the IndexedDB transaction completes on web
- Fixes compaction dropping already-persisted entries when writes or deletes are queued behind it
- Fixes writes queued during `Box.clear()` being dropped from memory

## 2.26.3

- Fixes compaction remaining disabled after a failed compaction (by [@hasntezcan](https://github.com/hasntezcan) in [#459](https://github.com/IO-Design-Team/hive_ce/pull/459))

## 2.26.2

- Fixes storing `Uint8List` views on web persisting the entire backing buffer instead of only the visible bytes (by [@Mihey-web](https://github.com/Mihey-web) in [#456](https://github.com/IO-Design-Team/hive_ce/pull/456))

## 2.26.1

- Adds `HiveConverter` and `GenerateAdapters.converters`

## 2.25.1

- Fixes `openBox` hanging on web when an IndexedDB database exists without its object store (by [@fabio-piazza](https://github.com/fabio-piazza) in [#370](https://github.com/IO-Design-Team/hive_ce/pull/370))
- Fixes `HiveObject` bindings after a failed transaction rollback (by [@wenyue](https://github.com/wenyue) in [#371](https://github.com/IO-Design-Team/hive_ce/pull/371))
- Flushes compacted box files to disk before replacing the box file (by [@adhammomen](https://github.com/adhammomen) in [#445](https://github.com/IO-Design-Team/hive_ce/pull/445))
- Keeps the `.lock` file when `openBox` fails because another process holds the lock (by [@SunnatilloShavkatov](https://github.com/SunnatilloShavkatov) in [#446](https://github.com/IO-Design-Team/hive_ce/pull/446))

## 2.25.0

- Speeds up binary serialization, UTF-8 decoding, type adapter lookups, and encrypted writes
- Speeds up `IsolatedHive` reads, writes, and watch events while reducing memory usage
- Speeds up box compaction while reducing memory usage
- Speeds up web batch writes, deletes, and `CollectionBox` (`getAllValues` and `deleteAll`)
- Fixes `IsolatedHive.openBox` failing when initialized from non-empty `bytes`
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
