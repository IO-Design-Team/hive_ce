import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';

/// Flutter extensions for boxes.
extension BoxX<T> on Box<T> {
  /// Returns a [ValueListenable] which notifies its listeners when an entry
  /// in the box changes.
  ///
  /// If [keys] filter is provided, only changes to entries with the
  /// specified keys notify the listeners.
  ValueListenable<Box<T>> listenable({List<dynamic>? keys}) =>
      _BoxListenable(this, keys?.toSet());
}

/// Flutter extensions for lazy boxes.
extension LazyBoxX<T> on LazyBox<T> {
  /// Returns a [ValueListenable] which notifies its listeners when an entry
  /// in the box changes.
  ///
  /// If [keys] filter is provided, only changes to entries with the
  /// specified keys notify the listeners.
  ValueListenable<LazyBox<T>> listenable({List<dynamic>? keys}) =>
      _BoxListenable(this, keys?.toSet());
}

class _BoxListenable<T, B extends BoxBase<T>> extends ChangeNotifier
    implements ValueListenable<B> {
  final B box;

  final Set<dynamic>? keys;

  StreamSubscription<BoxEvent>? _subscription;

  _BoxListenable(this.box, this.keys);

  @override
  void addListener(VoidCallback listener) {
    final hadListeners = hasListeners;
    super.addListener(listener);

    if (!hadListeners) {
      final keys = this.keys;
      if (keys != null && keys.isEmpty) return;

      _subscription = box.watch().listen((event) {
        if (keys == null || keys.contains(event.key)) {
          notifyListeners();
        }
      });
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);

    if (!hasListeners) {
      unawaited(_subscription?.cancel());
      _subscription = null;
    }
  }

  @override
  B get value => box;
}
