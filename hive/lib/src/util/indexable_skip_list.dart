import 'dart:collection';
import 'dart:math';
import 'package:meta/meta.dart';

/// Not part of public API
class IndexableSkipList<K, V> {
  static const _maxHeight = 32;

  final _Node<K, V> _head = _Node(
    null,
    null,
    List.filled(_maxHeight, null),
    List.filled(_maxHeight, 0),
  );

  // Cache one predecessor per level so mutations only search once.
  late final _previous = List.filled(_maxHeight, _head);

  final Random _random;

  final Comparator<K> _comparator;

  var _height = 1;

  var _length = 0;

  /// Not part of public API
  IndexableSkipList(this._comparator, [Random? random])
      : _random = random ?? Random();

  /// Not part of public API
  int get length => _length;

  /// Not part of public API
  Iterable<K> get keys => _KeyIterable(_head);

  /// Not part of public API
  Iterable<V> get values => _ValueIterable(_head);

  /// Not part of public API
  V? insert(K key, V? value) {
    final existingNode = _getNode(key, previous: _previous);
    if (existingNode != null) {
      final oldValue = existingNode.value;
      existingNode.value = value;
      return oldValue;
    }

    // calculate this new node's level
    var newLevel = 0;
    while (_random.nextBool() && newLevel < _maxHeight - 1) {
      newLevel++;
    }
    if (newLevel >= _height) {
      newLevel = _height++;
      _previous[newLevel] = _head;
    }

    final newNode = _Node<K, V>(
      key,
      value,
      List.filled(newLevel + 1, null),
      List.filled(newLevel + 1, 0),
    );

    var distance = 0;
    for (var level = 0; level < _height; level++) {
      final current = _previous[level];
      final next = current.next[level];
      if (level > newLevel) {
        if (next != null) next.width[level]++;
        continue;
      }

      // Each higher level adds the distance between its predecessor and
      // the one below. Split the existing span at the new node.
      if (level > 0) {
        var node = current;
        while (node != _previous[level - 1]) {
          node = node.next[level - 1] ??
              (throw StateError('Skip list is inconsistent.'));
          distance += node.width[level - 1];
        }
      }
      newNode.width[level] = distance + 1;
      if (next != null) next.width[level] -= distance;
      newNode.next[level] = next;
      current.next[level] = newNode;
    }

    _length++;
    return null;
  }

  /// Not part of public API
  V? delete(K key) {
    final node = _getNode(key, previous: _previous, deleting: true);
    if (node == null) return null;

    for (var level = _height - 1; level >= 0; level--) {
      final current = _previous[level];
      if (level > node.level) {
        final next = current.next[level];
        if (next != null) {
          next.width[level]--;
        }
      } else {
        final next = node.next[level];
        current.next[level] = next;
        if (next != null) {
          next.width[level] += node.width[level] - 1;
        }
      }
    }

    if (node.level == _height - 1 &&
        _height > 1 &&
        _head.next[node.level] == null) {
      _height--;
    }

    _length--;
    return node.value;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  V? get(K key) => _getNode(key)?.value;

  /// Not part of public API
  // TODO: write test
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  Iterable<V> valuesFromKey(K key) {
    final node = _getNode(key);
    final virtualHead = _Node(null, null, [node], [0]);
    return _ValueIterable(virtualHead);
  }

  _Node<K, V>? _getNode(
    K key, {
    List<_Node<K, V>>? previous,
    bool deleting = false,
  }) {
    var current = _head;
    _Node<K, V>? upper;
    _Node<K, V>? match;
    for (var level = _height - 1; level >= 0; level--) {
      while (true) {
        final next = current.next[level];
        // The upper bound was already compared on a higher level.
        if (next == null || next == upper) break;
        final comparison = _comparator(key, next.key as K);
        if (comparison == 0) {
          // Only deletion needs every predecessor of an existing key.
          if (!deleting) return next;
          match = next;
        }
        if (comparison <= 0) {
          upper = next;
          break;
        }
        current = next;
      }
      previous?[level] = current;
    }
    return match;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  V? getAt(int index) => _getNodeAt(index).value;

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  K? getKeyAt(int index) => _getNodeAt(index).key;

  _Node<K, V> _getNodeAt(int index) {
    RangeError.checkValidIndex(index, this);

    var prev = _head;
    _Node<K, V>? node;
    for (var level = _height - 1; level >= 0; level--) {
      node = prev.next[level];

      while (node != null && index >= node.width[level]) {
        index -= node.width[level];
        prev = node;
        node = node.next[level];
      }
    }

    if (node == null) {
      throw StateError('Skip list is inconsistent.');
    }
    return node;
  }

  /// Not part of public API
  void clear() {
    _height = 1;
    for (var i = 0; i < _maxHeight; i++) {
      _head.next[i] = null;
      _previous[i] = _head;
    }
    _height = 1;
    _length = 0;
  }
}

class _Node<K, V> {
  final K? key;

  V? value;

  final List<_Node<K, V>?> next;

  final List<int> width;

  int get level => next.length - 1;

  _Node(this.key, this.value, this.next, this.width);
}

abstract class _Iterator<K, V, E> implements Iterator<E> {
  _Node<K?, V?>? node;

  _Iterator(this.node);

  @override
  bool moveNext() => (node = node?.next[0]) != null;
}

class _KeyIterator<K, V> extends _Iterator<K, V, K> {
  _KeyIterator(_Node<K?, V?> super.node);

  @override
  K get current => node?.key ?? (throw StateError('No current element'));
}

@immutable
class _KeyIterable<K, V> extends IterableBase<K> {
  final _Node<K?, V?> head;

  const _KeyIterable(this.head);

  @override
  Iterator<K> get iterator => _KeyIterator(head);
}

class _ValueIterator<K, V> extends _Iterator<K, V, V> {
  _ValueIterator(_Node<K?, V?> super.node);

  @override
  V get current => node?.value ?? (throw StateError('No current element'));
}

@immutable
class _ValueIterable<K, V> extends IterableBase<V> {
  final _Node<K?, V?> head;

  const _ValueIterable(this.head);

  @override
  Iterator<V> get iterator => _ValueIterator(head);
}
