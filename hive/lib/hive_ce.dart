/// A lightweight and fast key-value database written in pure Dart.
///
/// Hive CE (Community Edition) is a continuation of Hive v2 supporting mobile,
/// desktop, and web platforms with no native dependencies.
///
/// Core APIs:
/// - [Hive]: Main entry point for initializing storage and opening boxes.
/// - [IsolatedHive]: Isolate-safe entry point for accessing boxes across
///   multiple isolates.
/// - [Box]: Key-value store that keeps values in memory for synchronous reads.
/// - [LazyBox]: Key-value store that reads values from disk on demand.
/// - [HiveAesCipher]: Built-in AES-256 encryption for boxes.
///
/// ```dart
/// import 'package:hive_ce/hive_ce.dart';
///
/// Future<void> main() async {
///   Hive.init('.');
///   final box = await Hive.openBox<String>('myBox');
///   await box.put('name', 'David');
///   print(box.get('name'));
/// }
/// ```
///
/// See the [Hive CE documentation](https://docs.hive.isar.community) for guides
/// and samples.
library;

export 'hive.dart';
