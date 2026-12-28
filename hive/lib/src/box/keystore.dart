import 'dart:collection';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:hive_ce/src/box/change_notifier.dart';
import 'package:hive_ce/src/box/default_key_comparator.dart';
import 'package:hive_ce/src/object/hive_object.dart';
import 'package:hive_ce/src/util/indexable_skip_list.dart';
import 'package:meta/meta.dart';

import 'package:hive_ce/src/box/box_base_impl.dart';

/// Not part of public API
@immutable
class KeyTransaction<E> {
  /// The frames written by this transaction
  final List<Frame> frames;

  /// The values that have been added
  final List<dynamic> added = [];

  /// The frames that have been deleted
  final Map<dynamic, Frame> deleted = HashMap();

  /// Not part of public API
  @visibleForTesting
  KeyTransaction([this.frames = const []]);
}

/// Not part of public API
class Keystore<E> {
  final BoxBase<E> _box;

  final ChangeNotifier _notifier;

  final IndexableSkipList<dynamic, Frame> _store;

  /// Not part of public API
  @visibleForTesting
  final ListQueue<KeyTransaction<E>> transactions = ListQueue();

  var _deletedEntries = 0;
  var _autoIncrement = -1;

  /// Not part of public API
  Keystore(this._box, this._notifier, KeyComparator? keyComparator)
      : _store = IndexableSkipList(keyComparator ?? defaultKeyComparator);

  /// Not part of public API
  factory Keystore.debug({
    Iterable<Frame> frames = const [],
    BoxBase<E>? box,
    ChangeNotifier? notifier,
    KeyComparator keyComparator = defaultKeyComparator,
  }) {
    final keystore = Keystore<E>(
      box ?? BoxBaseImpl.nullImpl<E>(),
      notifier ?? ChangeNotifier(),
      keyComparator,
    );
    for (final frame in frames) {
      keystore.insert(frame);
    }
    return keystore;
  }

  /// Not part of public API
  int get deletedEntries => _deletedEntries;

  /// Not part of public API
  int get length => _store.length;

  /// Not part of public API
  Iterable<Frame> get frames => _store.values;

  /// Frames currently persisted on disk, excluding uncommitted transactions
  Iterable<Frame> get committedFrames sync* {
    if (transactions.isEmpty) {
      yield* _store.values;
      return;
    }

    for (final frame in _store.values) {
      if (frame.offset != -1) yield frame;
    }

    // An unwritten overwrite or delete holds the persisted frame for rollback.
    for (final transaction in transactions) {
      if (transaction.frames.first.offset != -1) continue;
      for (final frame in transaction.deleted.values) {
        if (frame.offset != -1) yield frame;
      }
    }
  }

  /// Not part of public API
  void resetDeletedEntries() {
    _deletedEntries = 0;
  }

  /// Not part of public API
  int autoIncrement() {
    return ++_autoIncrement;
  }

  /// Not part of public API
  void updateAutoIncrement(int key) {
    if (key > _autoIncrement) {
      _autoIncrement = key;
    }
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  bool containsKey(dynamic key) {
    return _store.get(key) != null;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  dynamic keyAt(int index) {
    return _store.getKeyAt(index);
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  Frame? get(dynamic key) {
    return _store.get(key);
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  Frame? getAt(int index) {
    return _store.getAt(index);
  }

  /// Not part of public API
  Iterable<dynamic> getKeys() {
    return _store.keys;
  }

  /// Not part of public API
  Iterable<E> getValues() {
    return _store.values.map((e) => e.value as E);
  }

  /// Not part of public API
  Iterable<E> getValuesBetween([dynamic startKey, dynamic endKey]) sync* {
    Iterable<Frame> iterable;
    if (startKey != null) {
      iterable = _store.valuesFromKey(startKey);
    } else {
      iterable = _store.values;
    }

    for (final frame in iterable) {
      yield frame.value as E;

      if (frame.key == endKey) break;
    }
  }

  /// Not part of public API
  Stream<BoxEvent> watch({dynamic key}) {
    return _notifier.watch(key: key);
  }

  /// Not part of public API
  Frame? insert(Frame frame, {bool notify = true, bool lazy = false}) {
    final value = frame.value;
    Frame? deletedFrame;

    if (!frame.deleted) {
      final key = frame.key;
      if (key is int && key > _autoIncrement) {
        _autoIncrement = key;
      }

      if (value is HiveObjectMixin) {
        value.init(key, _box);
      }

      deletedFrame = _store.insert(key, lazy ? frame.toLazy() : frame);
    } else {
      deletedFrame = _store.delete(frame.key);
    }

    if (deletedFrame != null) {
      _deletedEntries++;
      if (deletedFrame.value is HiveObjectMixin &&
          !identical(deletedFrame.value, value)) {
        (deletedFrame.value as HiveObjectMixin).dispose();
      }
    }

    if (notify && (!frame.deleted || deletedFrame != null)) {
      _notifier.notify(frame, deletedValue: deletedFrame?.value);
    }

    return deletedFrame;
  }

  /// Not part of public API
  void hydrateFrames(Object? Function(Frame frame) readValue) {
    _store.replaceValues((frame) {
      final value = readValue(frame);
      if (value is HiveObjectMixin) {
        value.init(frame.key, _box);
      }
      return Frame(
        frame.key,
        value,
        length: frame.length,
        offset: frame.offset,
      );
    });
  }

  /// Not part of public API
  bool beginTransaction(List<Frame> newFrames) {
    final transaction = KeyTransaction<E>(newFrames);
    for (final frame in newFrames) {
      if (!frame.deleted) {
        transaction.added.add(frame.key);
      }

      final deletedFrame = insert(frame);
      if (deletedFrame != null) {
        transaction.deleted[frame.key] = deletedFrame;
      }
    }

    if (transaction.added.isNotEmpty || transaction.deleted.isNotEmpty) {
      transactions.add(transaction);
      return true;
    } else {
      return false;
    }
  }

  /// Not part of public API
  void commitTransaction() {
    transactions.removeFirst();
  }

  KeyTransaction<E>? _findPendingTransaction(dynamic key) {
    for (final t in transactions) {
      if (t.deleted.containsKey(key) || t.added.contains(key)) {
        return t;
      }
    }
    return null;
  }

  /// Not part of public API
  void cancelTransaction() {
    final canceled = transactions.removeFirst();

    for (final entry in canceled.deleted.entries) {
      final key = entry.key;
      final deletedFrame = entry.value;
      final next = _findPendingTransaction(key);
      if (next != null) {
        next.deleted[key] = deletedFrame;
        continue;
      }

      final restoredValue = deletedFrame.value;
      final replacedValue = _store.insert(key, deletedFrame)?.value;
      if (replacedValue is HiveObjectMixin &&
          !identical(replacedValue, restoredValue)) {
        replacedValue.dispose();
      }
      // Restore the object's binding before publishing the rollback.
      if (restoredValue is HiveObjectMixin && restoredValue.box == null) {
        restoredValue.init(key, _box);
      }
      _notifier.notify(deletedFrame);
    }

    for (final key in canceled.added) {
      if (canceled.deleted.containsKey(key)) continue;

      final next = _findPendingTransaction(key);
      if (next != null) {
        next.deleted.remove(key);
        continue;
      }

      final deletedValue = _store.delete(key)?.value;
      if (deletedValue is HiveObjectMixin) {
        deletedValue.dispose();
      }
      _notifier.notify(Frame.deleted(key), deletedValue: deletedValue);
    }
  }

  /// Not part of public API
  int clear() {
    final frameList = frames.toList();
    var cleared = frameList.length;

    _store.clear();
    _deletedEntries = 0;
    _autoIncrement = -1;

    if (transactions.isNotEmpty) {
      final pending = HashSet<Frame>.identity();
      for (final transaction in transactions) {
        // Undo the effect of queued writes on the number of entries cleared.
        cleared += transaction.deleted.length - transaction.added.length;
        transaction.deleted.removeWhere((_, frame) => !pending.contains(frame));
        _deletedEntries += transaction.deleted.length;
        pending.addAll(transaction.frames);
        transaction.added.whereType<int>().forEach(updateAutoIncrement);
      }

      // Keep the latest queued value for each key without notifying twice.
      frameList.removeWhere((frame) {
        if (!pending.contains(frame)) return false;
        _store.insert(frame.key, frame);
        return true;
      });
    }

    for (final frame in frameList) {
      if (frame.value is HiveObjectMixin) {
        (frame.value as HiveObjectMixin).dispose();
      }
      _notifier.notify(Frame.deleted(frame.key), deletedValue: frame.value);
    }

    return cleared;
  }

  /// Not part of public API
  Future close() {
    return _notifier.close();
  }
}
