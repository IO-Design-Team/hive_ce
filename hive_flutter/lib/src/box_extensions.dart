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
      _BoxListenable(this, watch, keys?.toSet());
}

/// Flutter extensions for lazy boxes.
extension LazyBoxX<T> on LazyBox<T> {
  /// Returns a [ValueListenable] which notifies its listeners when an entry
  /// in the box changes.
  ///
  /// If [keys] filter is provided, only changes to entries with the
  /// specified keys notify the listeners.
  ValueListenable<LazyBox<T>> listenable({List<dynamic>? keys}) =>
      _BoxListenable(this, watch, keys?.toSet());
}

/// Flutter extensions for isolated boxes.
extension IsolatedBoxX<T> on IsolatedBox<T> {
  /// Returns a [ValueListenable] which notifies its listeners when an entry
  /// in the box changes.
  ///
  /// If [keys] filter is provided, only changes to entries with the
  /// specified keys notify the listeners.
  ValueListenable<IsolatedBox<T>> listenable({List<dynamic>? keys}) =>
      _BoxListenable(this, watch, keys?.toSet());
}

/// Flutter extensions for isolated lazy boxes.
extension IsolatedLazyBoxX<T> on IsolatedLazyBox<T> {
  /// Returns a [ValueListenable] which notifies its listeners when an entry
  /// in the box changes.
  ///
  /// If [keys] filter is provided, only changes to entries with the
  /// specified keys notify the listeners.
  ValueListenable<IsolatedLazyBox<T>> listenable({List<dynamic>? keys}) =>
      _BoxListenable(this, watch, keys?.toSet());
}

class _BoxListenable<B> extends ChangeNotifier implements ValueListenable<B> {
  final B box;

  final Stream<BoxEvent> Function() _watch;

  final Set<dynamic>? keys;

  StreamSubscription<BoxEvent>? _subscription;

  _BoxListenable(this.box, this._watch, this.keys);

  @override
  void addListener(VoidCallback listener) {
    final hadListeners = hasListeners;
    super.addListener(listener);

    if (!hadListeners) {
      final keys = this.keys;
      if (keys != null && keys.isEmpty) return;

      _subscription = _watch().listen((event) {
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
