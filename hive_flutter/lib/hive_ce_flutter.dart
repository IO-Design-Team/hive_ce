/// Flutter extensions for Hive CE.
///
/// Simplifies using Hive CE in Flutter applications:
/// - [HiveX.initFlutter] and [IsolatedHiveX.initFlutter] configure the storage
///   directory automatically via `path_provider` and enable native zlib CRC32.
/// - Registers built-in `ColorAdapter` and `TimeOfDayAdapter` adapters.
/// - Automatically flushes open boxes when the app lifecycle transitions to
///   paused.
/// - Adds [BoxX.listenable] and [LazyBoxX.listenable] for rebuilding widgets
///   when box entries change.
///
/// ```dart
/// import 'package:hive_ce_flutter/hive_ce_flutter.dart';
///
/// Future<void> main() async {
///   await Hive.initFlutter();
///   final box = await Hive.openBox<bool>('settings');
///   await box.put('darkMode', true);
/// }
/// ```
///
/// See the [Hive CE Flutter documentation](https://docs.hive.isar.community/#/basics/hive_in_flutter)
/// for full usage details.
library;

export 'hive_flutter.dart';
