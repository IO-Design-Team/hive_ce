/// Code generator for Hive CE.
///
/// Automatically generates `TypeAdapter` implementations from
/// `@GenerateAdapters` (or `@HiveType`) annotations and generates a
/// `HiveRegistrar` extension to register all adapters in a single call.
///
/// Add `@GenerateAdapters` to a file (for example `lib/hive/hive_adapters.dart`):
///
/// ```dart
/// import 'package:hive_ce/hive_ce.dart';
/// import 'person.dart';
///
/// @GenerateAdapters([AdapterSpec<Person>()])
/// part 'hive_adapters.g.dart';
/// ```
///
/// Run `build_runner` to generate the adapters and `hive_registrar.g.dart`:
///
/// ```sh
/// dart run build_runner build
/// ```
///
/// Then register every generated adapter at startup:
///
/// ```dart
/// import 'package:hive_ce/hive_ce.dart';
/// import 'package:your_package/hive/hive_registrar.g.dart';
///
/// void main() {
///   Hive
///     ..init('.')
///     ..registerAdapters();
/// }
/// ```
///
/// See the [Generate adapters guide](https://docs.hive.isar.community/#/custom-objects/generate_adapters)
/// for full usage details.
library;

export 'hive_generator.dart';
