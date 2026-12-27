<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent_dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg">
    <img alt="Hive CE" src="https://raw.githubusercontent.com/IO-Design-Team/hive_ce/main/.github/logo_transparent.svg" width="350px">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml"><img src="https://github.com/IO-Design-Team/hive_ce/actions/workflows/test.yml/badge.svg" alt="Dart CI"></a>
  <a href="https://pub.dev/packages/hive_ce_flutter"><img src="https://img.shields.io/pub/v/hive_ce_flutter?label=pub.dev&labelColor=18181B&color=D97706&logo=dart" alt="Pub Version"></a>
  <a href="https://github.com/IO-Design-Team/hive_ce/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-BSD_3--Clause-D97706.svg?labelColor=18181B&logo=bsd" alt="License"></a>
</p>

Flutter extension for [hive_ce](https://pub.dev/packages/hive_ce).

### [Documentation & Samples](https://docs.hive.isar.community) 📖

## Features

- `Hive.initFlutter()` and `IsolatedHive.initFlutter()` for automatic storage directory setup
- Built-in `ColorAdapter` and `TimeOfDayAdapter` registration
- Native zlib CRC32 and AES-256-CBC acceleration for faster box opens and encrypted operations
- Automatic flushing of open boxes when the app is hidden or detached

## Usage

```dart
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

void main() async {
  await Hive.initFlutter();
  final box = await Hive.openBox('settings');
  box.put('darkMode', true);
}
```

See the [Hive CE documentation](https://docs.hive.isar.community/#/basics/hive_in_flutter) for full usage details.
