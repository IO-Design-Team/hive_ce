/// Flutter extensions and exports for Hive CE.
///
/// Prefer importing `package:hive_ce_flutter/hive_ce_flutter.dart` in
/// application code.
///
/// Provides [HiveX.initFlutter] and [IsolatedHiveX.initFlutter] for automatic
/// storage setup, native zlib CRC32 and AES-256-CBC acceleration, built-in
/// `ColorAdapter` and `TimeOfDayAdapter` registration, and automatic flushing
/// of open boxes when the app is hidden or detached.
///
/// See the [Hive CE Flutter documentation](https://docs.hive.isar.community/basics/hive_in_flutter)
/// for full usage details.
library;

export 'package:hive_ce/hive_ce.dart';

export 'src/box_extensions.dart';
export 'src/hive_extensions.dart';
export 'src/isolated_hive_extensions.dart';
export 'src/watch_box_builder.dart';
