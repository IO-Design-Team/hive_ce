<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent_dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg">
    <img alt="Hive CE" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg" width="350px">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml"><img src="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml/badge.svg" alt="Dart CI"></a>
  <a href="https://pub.dev/packages/hive_ce_generator"><img src="https://img.shields.io/pub/v/hive_ce_generator?label=pub.dev&labelColor=18181B&color=D97706&logo=dart" alt="Pub Version"></a>
  <a href="https://github.com/IO-Design-Team/hive_ce/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-BSD_3--Clause-D97706.svg?labelColor=18181B&logo=bsd" alt="License"></a>
</p>

Code generator for [hive_ce](https://pub.dev/packages/hive_ce) that automatically generates `TypeAdapter`s and registers them via `HiveRegistrar`.

### [Documentation & Samples](https://docs.hive.isar.community) 📖

## Usage

Create `lib/hive/hive_adapters.dart`:

```dart
import 'package:hive_ce/hive_ce.dart';
import 'person.dart';

@GenerateAdapters([AdapterSpec<Person>()])
part 'hive_adapters.g.dart';
```

Run `build_runner`:

```sh
dart run build_runner build
```

Register all generated adapters in one call:

```dart
import 'package:hive_ce/hive_ce.dart';
import 'package:your_package/hive/hive_registrar.g.dart';

void main() {
  Hive
    ..init('.')
    ..registerAdapters();
}
```

See the [Generate adapters guide](https://docs.hive.isar.community/#/custom-objects/generate_adapters) for full usage details, field converters, and schema migration.
