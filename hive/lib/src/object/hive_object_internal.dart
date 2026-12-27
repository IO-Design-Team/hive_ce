// Deprecated: https://docs.hive.isar.community/deprecated/hive_object
// Kept for backwards compatibility only; avoid new work here.

part of 'hive_object.dart';

/// Not part of public API
extension HiveObjectInternal on HiveObjectMixin {
  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  void init(dynamic key, BoxBase box) {
    if (_box != null) {
      if (_box != box) {
        throw HiveError('The same instance of a HiveObject cannot '
            'be stored in two different boxes.');
      } else if (_key != key) {
        throw HiveError('The same instance of a HiveObject cannot '
            'be stored with two different keys ("$_key" and "$key").');
      }
    }
    _box = box;
    _key = key;
  }

  /// Not part of public API
  void dispose() {
    for (final list in _hiveLists.keys) {
      (list as HiveListImpl).invalidate();
    }

    _hiveLists.clear();

    _box = null;
    _key = null;
  }

  /// Not part of public API
  void linkHiveList(HiveList list) {
    _requireInitialized();
    _hiveLists[list] = (_hiveLists[list] ?? 0) + 1;
  }

  /// Not part of public API
  void unlinkHiveList(HiveList list) {
    final currentIndex = _hiveLists[list];
    if (currentIndex == null) {
      throw StateError('HiveList is not linked to this object.');
    }
    final newIndex = _hiveLists[list] = currentIndex - 1;
    if (newIndex <= 0) {
      _hiveLists.remove(list);
    }
  }

  /// Not part of public API
  bool isInHiveList(HiveList list) {
    return _hiveLists.containsKey(list);
  }

  /// Not part of public API
  @visibleForTesting
  Map<HiveList, int> get debugHiveLists => _hiveLists;
}
