// Deprecated: https://docs.hive.isar.community/deprecated/hive_list
// Kept for backwards compatibility only; avoid new work here.

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/object/hive_list_impl.dart';
import 'package:meta/meta.dart';

/// Allows defining references to other [HiveObjectMixin]s.
@experimental
abstract class HiveList<E extends HiveObjectMixin> extends HiveCollection<E>
    implements List<E> {
  /// Create a new HiveList which can contain HiveObjects from [box].
  factory HiveList(Box box, {List<E>? objects}) =>
      HiveListImpl(box, objects: objects);

  /// Disposes this list. It is important to call this method when the list is
  /// no longer used to avoid memory leaks.
  void dispose();

  /// Casts the list to a new HiveList.
  HiveList<T> castHiveList<T extends HiveObjectMixin>();
}
