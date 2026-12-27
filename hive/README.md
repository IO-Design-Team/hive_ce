<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent_dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg">
    <img alt="Hive CE" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg" width="350px">
  </picture>
</p>
<h2 align="center">Fast, Enjoyable & Secure NoSQL Database</h2>

<p align="center">
  <a href="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml"><img src="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml/badge.svg" alt="Dart CI"></a>
  <a href="https://codecov.io/gh/IO-Design-Team/hive_ce"><img src="https://codecov.io/gh/IO-Design-Team/hive_ce/graph/badge.svg?token=ODO2JA4286" alt="codecov"></a>
  <a href="https://pub.dev/packages/hive_ce"><img src="https://img.shields.io/pub/v/hive_ce?label=pub.dev&labelColor=18181B&color=D97706&logo=dart" alt="Pub Version"></a>
  <a href="https://github.com/IO-Design-Team/hive_ce/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-BSD_3--Clause-D97706.svg?labelColor=18181B&logo=bsd" alt="License"></a>
</p>

<p align="center">
  <a href="https://pubstats.dev/packages/hive_ce"><img src="https://pubstats.dev/badges/packages/hive_ce/popularity.svg" alt="PubStats Popularity"></a>
  <a href="https://pubstats.dev/packages/hive_ce"><img src="https://pubstats.dev/badges/packages/hive_ce/rank.svg" alt="PubStats Rank"></a>
  <a href="https://pubstats.dev/packages/hive_ce"><img src="https://pubstats.dev/badges/packages/hive_ce/dependents.svg" alt="PubStats Dependents"></a>
</p>

Hive CE is a lightweight and blazing fast key-value database written in pure Dart. Inspired by [Bitcask](https://en.wikipedia.org/wiki/Bitcask).

### [Documentation & Samples](https://docs.hive.isar.community) 📖

## Features

- 🚀 Cross platform: mobile, desktop, browser
- ⚡ Great performance (see [benchmarks](#benchmarks))
- ❤️ Simple, powerful, & intuitive API
- 🔒 Strong encryption built in
- 🎈 **NO** native dependencies
- 🔋 Batteries included

## New features in Hive CE

Hive CE is a spiritual continuation of Hive v2 with the following new features:

- **Tooling**
  - Hive CE Inspector DevTools extension to browse and search the contents of your boxes
- **Platforms**
  - Isolate support through `IsolatedHive`
  - Flutter web WASM support
- **Code generation**
  - Generate adapters with the `GenerateAdapters` annotation instead of annotating every type and field
  - Generate adapters for classes outside the current package
  - Register every generated adapter in one call with the `HiveRegistrar` extension
  - Support for Freezed, constructor parameter defaults, and named imports
  - Custom field conversion with `HiveConverter` and `GenerateAdapters.converters`
- **Types**
  - Built-in support for `Set` and `Duration`
  - `DateTime` and `Duration` keep microsecond precision
  - Type IDs up to `65439` instead of `223`
- **Performance**
  - Faster batch writes and opening of large boxes, including encrypted boxes
  - Lazy boxes open several times faster
  - `IsolatedHive` individual writes are faster than Hive CE
  - See the [benchmarks](#benchmarks)

## Packages

| Package | Pub | Description |
| --- | --- | --- |
| [`hive_ce`](https://pub.dev/packages/hive_ce) | [![Pub Version](https://img.shields.io/pub/v/hive_ce?label=pub.dev&labelColor=18181B&color=D97706&logo=dart)](https://pub.dev/packages/hive_ce) | Core pure-Dart key-value database with encryption and isolate support |
| [`hive_ce_flutter`](https://pub.dev/packages/hive_ce_flutter) | [![Pub Version](https://img.shields.io/pub/v/hive_ce_flutter?label=pub.dev&labelColor=18181B&color=D97706&logo=dart)](https://pub.dev/packages/hive_ce_flutter) | Flutter integration with `initFlutter()`, built-in Flutter adapters, and native CRC32 and AES-256-CBC |
| [`hive_ce_generator`](https://pub.dev/packages/hive_ce_generator) | [![Pub Version](https://img.shields.io/pub/v/hive_ce_generator?label=pub.dev&labelColor=18181B&color=D97706&logo=dart)](https://pub.dev/packages/hive_ce_generator) | Code generator for `TypeAdapter`s and `HiveRegistrar` |

## Getting Started

Hive CE requires Dart 3.4 or later. Ensure that you have the following in your `pubspec.yaml` file:

```yaml
environment:
  sdk: ^3.4.0
```

## Usage

You can use Hive CE just like a map. Writes are readable immediately, but a write can be lost if the process is killed before its future completes. On the VM, `flush()` waits for pending writes and flushes them to disk.

<!-- embedme readme/usage.dart -->

```dart
import 'package:hive_ce/hive_ce.dart';

void example() {
  final box = Hive.box('myBox');
  box.put('name', 'David');
  final name = box.get('name');
  print('Name: $name');
}

```

## Hive CE Inspector

Browse and search your open Hive boxes directly inside Flutter DevTools with the bundled Hive CE Inspector extension.

![Hive CE Inspector](https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/hive/screenshots/inspector_box_view.png)

## Benchmarks

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/speed_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/speed.svg">
  <img alt="Standard speed benchmarks" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/speed.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/encrypted_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/encrypted.svg">
  <img alt="Encrypted storage benchmarks" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/encrypted.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/compaction_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/compaction.svg">
  <img alt="Database compaction benchmarks" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/compaction.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/large_values_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/large_values.svg">
  <img alt="Large binary value benchmarks" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/large_values.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/memory_dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/memory.svg">
  <img alt="Memory and database size benchmarks" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/benchmarks/charts/memory.svg">
</picture>

<details>
<summary>Measurement details</summary>

- macOS release build on an Apple M3 Max. All results are averages of three runs.
- Hive CE and IsolatedHive use native CRC32 (zlib) and AES-256-CBC through their respective `initFlutter()` calls from `package:hive_ce_flutter`.
- Standard, encrypted, and memory workloads use 10,000 structured objects keyed by string ID (including integers, UTF-8 strings, a double, a boolean, a UTC `DateTime`, a `List<String>`, and a `Map<String, String>`). Random reads and individual writes measure 1,000 operations.
- Batch and individual writes include a flush where needed. Hive v4, sqflite, drift, and ObjectBox commit each individual write.
- The open-and-read timing loads keys for lazy boxes and values for other databases. The memory read measures loading values for every database. Batch write memory includes creating the input values.
- Encryption compares the ten configurations supporting AES-256 encryption: built-in encryption for Hive CE, IsolatedHive, Hive v2, and Hive v4; `SQLite3MultipleCiphers` (`sqlcipher` mode with a raw 256-bit key) for `sqflite` and `drift`; and a PointyCastle AES-256-CBC `SembastCodec` for `sembast`.
- Compaction writes 25,000 objects with auto-compaction disabled, deletes 90% (22,500), and measures `compact()` / `VACUUM` time and peak RSS on the nine databases that support explicit compaction.
- The 1 MiB reopen timer stops before the payloads are read back for validation. Hive v4 stores the values as base64 strings, and Sembast uses its Blob type.

</details>

[Run the benchmarks](https://github.com/IO-Design-Team/hive_ce/tree/main/benchmarks)
