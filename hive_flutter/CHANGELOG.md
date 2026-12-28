## 2.8.0

- Accelerates native AES-256-CBC on Android and Linux using hardware AES-NI and ARMv8 Crypto Extensions
- Speeds up native AES-256-CBC on Apple platforms by caching `CCCryptorRef` handles per key
- Switches Windows native AES-256-CBC to `bcrypt.dll` (CNG) with no C compiler requirement, and caches key handles when a C compiler is available
- Installs native secure random IV acceleration for faster encrypted writes
- Reduces allocations and hardens fallback error handling in native zlib CRC32 checksums

## 2.7.0

- `initFlutter` installs native AES-256-CBC acceleration using CommonCrypto on Apple platforms and a bundled C implementation on Android, Linux, and Windows
- Flushes open boxes on `hidden` and `detached` app lifecycle states instead of `paused`, and deduplicates the lifecycle observer across `initFlutter` calls
- Requires `hive_ce` `^2.27.0`
- Updates README and API deprecation comments

## 2.6.4

- Updates pub.dev metadata, README, library-level API documentation, and example app branding

## 2.6.3

- Updates pub.dev metadata, README, and API documentation

## 2.6.2

- Updates pub.dev metadata

## 2.6.1

- Skips compiling the Windows zlib build hook when no C compiler is configured

## 2.6.0

- `initFlutter` sets up Hive to compute checksums with zlib, which speeds up opening large boxes
- Updates minimum Dart SDK version to 3.10.0

## 2.5.0

- `initFlutter` flushes every open box when the app is paused

## 2.4.0

- Adds `MaterialUiTimeOfDayAdapter` for the `TimeOfDay` class from `package:material_ui`
- Adds `useMaterialUi` flag to `initFlutter` to register `MaterialUiTimeOfDayAdapter` instead of `TimeOfDayAdapter`
- Updates minimum Flutter version to 3.44.0
- `Hive.initFlutter` uses absolute paths as-is without calling `getApplicationDocumentsDirectory` (by [@jheld](https://github.com/jheld) in [#293](https://github.com/IO-Design-Team/hive_ce/pull/293))
- `IsolatedHive.initFlutter` also uses absolute paths as-is

## 2.3.4

- Adds `hive_ce_flutter.dart` to make the publish action happy

## 2.3.3

- Catch exception when Flutter engine is not available in `IsolatedHive.initFlutter`

## 2.3.2

- Fixes an issue with the `ColorAdapter` reading legacy color data

## 2.3.1

- Fixes web compatibility check

## 2.3.0

- Adds `IsolatedHive.initFlutter`
- Allows changing the type ids of `ColorAdapter` and `TimeOfDayAdapter`

## 2.2.0

- Fixes deprecation of `Color.value`

## 2.1.0

- Does not crash with multiple calls to `initFlutter`

## 2.0.0

- BREAKING: Registers `ColorAdapter` and `TimeOfDayAdapter` in `Hive.initFlutter`
  - MIGRATION: Remove external registration of `ColorAdapter` and `TimeOfDayAdapter`

## 1.2.0

- The first release of hive_ce_flutter
