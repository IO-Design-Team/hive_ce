import 'dart:io';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/box/default_compaction_strategy.dart';
import 'package:hive_ce/src/box/default_key_comparator.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/handler/isolated_box_handler.dart';
import 'package:hive_ce/src/util/logger.dart';
import 'package:isolate_channel/isolate_channel.dart';

/// Method call handler for Hive methods
Future<dynamic> handleHiveMethodCall(
  IsolateMethodCall call,
  IsolateConnection connection,
  Map<String, IsolatedBoxHandler> boxHandlers,
) async {
  switch (call.method) {
    case 'init':
      Hive.init(call.arguments['path']);
      (Hive as HiveImpl).setIsolated();
      final loggerLevel = call.arguments['logger_level'];
      Logger.level = LoggerLevel.values.byName(loggerLevel);
    case 'openBox':
      final name = call.arguments['name'];
      final lazy = call.arguments['lazy'];

      if (boxHandlers.containsKey(name)) {
        // Ensure this is a valid `openBox` call
        if (lazy) {
          Hive.lazyBox<Uint8List>(name);
        } else {
          Hive.box<Uint8List>(name);
        }
        return;
      }

      final keyCrc = call.arguments['keyCrc'];
      final keyComparator =
          call.arguments['keyComparator'] ?? defaultKeyComparator;
      final compactionStrategyJson =
          (call.arguments['compactionStrategy'] as Map?)
              ?.cast<String, dynamic>();
      final compactionStrategy = compactionStrategyJson == null
          ? defaultCompactionStrategy
          : IsolatedCompactionStrategy.fromJson(compactionStrategyJson)
              .resolve();
      final crashRecovery = call.arguments['crashRecovery'];
      final path = call.arguments['path'];
      final bytes = call.arguments['bytes'];
      final collection = call.arguments['collection'];

      final BoxBase<Uint8List> box;
      if (lazy) {
        box = await (Hive as HiveImpl).openLazyBox<Uint8List>(
          name,
          keyCrc: keyCrc,
          keyComparator: keyComparator,
          compactionStrategy: compactionStrategy,
          crashRecovery: crashRecovery,
          path: path,
          collection: collection,
        );
      } else {
        box = await (Hive as HiveImpl).openBox<Uint8List>(
          name,
          keyCrc: keyCrc,
          keyComparator: keyComparator,
          compactionStrategy: compactionStrategy,
          crashRecovery: crashRecovery,
          path: path,
          bytes: bytes,
          collection: collection,
        );
      }

      boxHandlers[name] = IsolatedBoxHandler(box, connection);
    case 'flush':
      await Hive.flush();
    case 'deleteClosedBox':
      final name = call.arguments['name'] as String;
      // Check in the worker because another client may have reopened the name.
      if (Hive.isBoxOpen(name)) return false;
      final file = File(call.arguments['path']);
      await Hive.deleteBoxFromDisk(name, path: file.parent.path);
      return true;
    case 'deleteBoxFromDisk':
      final name = call.arguments['name'] as String;
      boxHandlers.remove(name)?.close();
      await Hive.deleteBoxFromDisk(
        name,
        path: call.arguments['path'],
      );
    case 'boxExists':
      return await Hive.boxExists(
        call.arguments['name'],
        path: call.arguments['path'],
      );
    case 'unregisterBox':
      boxHandlers.remove(call.arguments['name'])?.close();
    default:
      return call.notImplemented();
  }
}
