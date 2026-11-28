import 'dart:collection';
import 'dart:typed_data';

import 'package:meta/meta.dart';

const _capacity = 64;
const _maxEntries = 63;
const _minFill = 32;
const _maxHeight = 16;

final class _InternalNode<K> {
  final keys = List<K?>.filled(_capacity - 1, null);
  final children = List<Object?>.filled(_capacity, null);
  final counts = Int32List(_capacity);
  var count = 0;

  (K, _InternalNode<K>, int, int) split() {
    final promoted = keys[_minFill - 1] as K;
    keys[_minFill - 1] = null;

    final newRight = _InternalNode<K>();
    final rKeys = newRight.keys;
    final rChildren = newRight.children;
    final rCounts = newRight.counts;

    for (var i = _minFill; i < _capacity - 1; i++) {
      rKeys[i - _minFill] = keys[i];
      keys[i] = null;
    }

    var rightTotal = 0;
    for (var i = _minFill; i < _capacity; i++) {
      final dst = i - _minFill;
      rChildren[dst] = children[i];
      final childCount = counts[i];
      rCounts[dst] = childCount;
      rightTotal += childCount;
      children[i] = null;
      counts[i] = 0;
    }

    var leftTotal = 0;
    for (var i = 0; i < _minFill; i++) {
      leftTotal += counts[i];
    }

    count = _minFill;
    newRight.count = _minFill;
    return (promoted, newRight, leftTotal, rightTotal);
  }

  void mergeWithRight(K sepKey, _InternalNode<K> right) {
    final leftCount = count;
    final rightCount = right.count;
    keys[leftCount - 1] = sepKey;
    for (var i = 0; i < rightCount - 1; i++) {
      keys[leftCount + i] = right.keys[i];
      right.keys[i] = null;
    }
    for (var i = 0; i < rightCount; i++) {
      children[leftCount + i] = right.children[i];
      counts[leftCount + i] = right.counts[i];
      right.children[i] = null;
      right.counts[i] = 0;
    }
    count = leftCount + rightCount;
    right.count = 0;
  }

  void removeChildAt(int removedChildIdx) {
    final newCount = count - 1;
    for (var i = removedChildIdx - 1; i < newCount - 1; i++) {
      keys[i] = keys[i + 1];
    }
    for (var i = removedChildIdx; i < newCount; i++) {
      children[i] = children[i + 1];
      counts[i] = counts[i + 1];
    }
    keys[newCount - 1] = null;
    children[newCount] = null;
    counts[newCount] = 0;
    count = newCount;
  }

  (K, int) borrowFromLeft(_InternalNode<K> left, K parentSep) {
    final leftLast = left.count - 1;
    final movedChild = left.children[leftLast] as Object;
    final movedCount = left.counts[leftLast];
    final movedKey = left.keys[leftLast - 1] as K;

    for (var i = count - 1; i > 0; i--) {
      keys[i] = keys[i - 1];
    }
    for (var i = count; i > 0; i--) {
      children[i] = children[i - 1];
      counts[i] = counts[i - 1];
    }
    keys[0] = parentSep;
    children[0] = movedChild;
    counts[0] = movedCount;
    count++;

    left.keys[leftLast - 1] = null;
    left.children[leftLast] = null;
    left.counts[leftLast] = 0;
    left.count = leftLast;
    return (movedKey, movedCount);
  }

  (K, int) borrowFromRight(_InternalNode<K> right, K parentSep) {
    final movedChild = right.children[0] as Object;
    final movedCount = right.counts[0];
    final movedKey = right.keys[0] as K;

    keys[count - 1] = parentSep;
    children[count] = movedChild;
    counts[count] = movedCount;
    count++;

    final newRightCount = right.count - 1;
    for (var i = 0; i < newRightCount - 1; i++) {
      right.keys[i] = right.keys[i + 1];
    }
    for (var i = 0; i < newRightCount; i++) {
      right.children[i] = right.children[i + 1];
      right.counts[i] = right.counts[i + 1];
    }
    right.keys[newRightCount - 1] = null;
    right.children[newRightCount] = null;
    right.counts[newRightCount] = 0;
    right.count = newRightCount;
    return (movedKey, movedCount);
  }
}

final class _LeafNode<K, V> {
  final keys = List<K?>.filled(_capacity, null);
  final values = List<V?>.filled(_capacity, null);
  var count = 0;
  _LeafNode<K, V>? next;

  void removeAt(int index) {
    final newCount = count - 1;
    for (var i = index; i < newCount; i++) {
      keys[i] = keys[i + 1];
      values[i] = values[i + 1];
    }
    keys[newCount] = null;
    values[newCount] = null;
    count = newCount;
  }

  void borrowFromLeft(_LeafNode<K, V> left) {
    final leftLast = left.count - 1;
    for (var i = count; i > 0; i--) {
      keys[i] = keys[i - 1];
      values[i] = values[i - 1];
    }
    keys[0] = left.keys[leftLast];
    values[0] = left.values[leftLast];
    left.keys[leftLast] = null;
    left.values[leftLast] = null;
    left.count = leftLast;
    count++;
  }

  void borrowFromRight(_LeafNode<K, V> right) {
    keys[count] = right.keys[0];
    values[count] = right.values[0];
    count++;

    final newRightCount = right.count - 1;
    for (var i = 0; i < newRightCount; i++) {
      right.keys[i] = right.keys[i + 1];
      right.values[i] = right.values[i + 1];
    }
    right.keys[newRightCount] = null;
    right.values[newRightCount] = null;
    right.count = newRightCount;
  }

  void mergeWithRight(_LeafNode<K, V> right) {
    final rCount = right.count;
    final offset = count;
    for (var i = 0; i < rCount; i++) {
      keys[offset + i] = right.keys[i];
      values[offset + i] = right.values[i];
      right.keys[i] = null;
      right.values[i] = null;
    }
    count = offset + rCount;
    right.count = 0;
    next = right.next;
    right.next = null;
  }
}

/// Not part of public API
class BPlusTree<K, V> {
  final Comparator<K> _comparator;

  Object _root;
  _LeafNode<K, V> _head;
  _LeafNode<K, V> _tail;
  var _height = 1;
  var _length = 0;

  /// Incremented whenever a key is added or removed, so iterators can detect
  /// that entries may have moved. Overwriting an existing key's value does not
  /// move entries and does not increment this.
  var _modCount = 0;

  final _pathNodes = List<_InternalNode<K>?>.filled(_maxHeight, null);
  final _pathIndices = Int32List(_maxHeight);

  BPlusTree._(this._comparator, _LeafNode<K, V> leaf)
      : _root = leaf,
        _head = leaf,
        _tail = leaf;

  /// Not part of public API
  factory BPlusTree(Comparator<K> comparator) => BPlusTree._(
        comparator,
        _LeafNode<K, V>(),
      );

  /// Not part of public API
  int get length => _length;

  /// Not part of public API
  bool get isEmpty => _length == 0;

  /// Not part of public API
  bool get isNotEmpty => _length > 0;

  /// Not part of public API
  Iterable<K> get keys => _BPlusKeyIterable<K, V>(this);

  /// Not part of public API
  Iterable<V> get values => _BPlusValueIterable<K, V>(this);

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  bool containsKey(K key) {
    if (_length == 0) return false;
    final leaf = _findLeaf(key);
    return _findInLeaf(leaf, key) >= 0;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  V? get(K key) {
    if (_length == 0) return null;
    final leaf = _findLeaf(key);
    final idx = _findInLeaf(leaf, key);
    return idx >= 0 ? leaf.values[idx] : null;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  V getAt(int index) {
    final (leaf, slot) = _locateAt(index);
    return leaf.values[slot] as V;
  }

  /// Not part of public API
  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  K getKeyAt(int index) {
    final (leaf, slot) = _locateAt(index);
    return leaf.keys[slot] as K;
  }

  /// Not part of public API
  Iterable<V> valuesFromKey(K startKey) {
    if (_length == 0) return const Iterable.empty();
    final leaf = _findLeaf(startKey);
    final idx = _findInLeaf(leaf, startKey);
    if (idx < 0) return const Iterable.empty();
    return _BPlusValuesFromIterable<K, V>(this, startKey);
  }

  /// Returns the leaf and slot of the first entry whose key is greater than
  /// (or, if [inclusive], equal to) [key]. The slot may equal the leaf's count,
  /// in which case iteration continues with the next leaf.
  (_LeafNode<K, V>, int) _seek(K key, {required bool inclusive}) {
    final leaf = _findLeaf(key);
    final pos = _findInLeaf(leaf, key);
    if (pos >= 0) return (leaf, inclusive ? pos : pos + 1);
    return (leaf, -pos - 1);
  }

  /// Not part of public API
  V? insert(K key, V value) {
    final tail = _tail;
    final tailCount = tail.count;
    if (tailCount > 0 && _comparator(key, tail.keys[tailCount - 1] as K) > 0) {
      if (tailCount < _maxEntries) {
        tail.keys[tailCount] = key;
        tail.values[tailCount] = value;
        tail.count = tailCount + 1;
        _incrementRightSpine();
        _length++;
        _modCount++;
        return null;
      }

      final newTail = _LeafNode<K, V>()
        ..keys[0] = key
        ..values[0] = value
        ..count = 1;
      tail.next = newTail;
      _tail = newTail;
      _insertTailLeaf(key, newTail);
      _length++;
      _modCount++;
      return null;
    }

    final depth = _height - 1;
    final _LeafNode<K, V> leaf;
    final int pos;
    try {
      leaf = _findLeafWithPath(key);
      pos = _findInLeaf(leaf, key);
    } catch (_) {
      _clearPath(depth);
      rethrow;
    }
    if (pos >= 0) {
      final oldValue = leaf.values[pos];
      leaf.values[pos] = value;
      _clearPath(depth);
      return oldValue;
    }

    final insertIdx = -pos - 1;
    final count = leaf.count;
    final keys = leaf.keys;
    final values = leaf.values;
    for (var i = count; i > insertIdx; i--) {
      keys[i] = keys[i - 1];
      values[i] = values[i - 1];
    }
    keys[insertIdx] = key;
    values[insertIdx] = value;
    leaf.count = count + 1;

    if (leaf.count < _capacity) {
      for (var level = 0; level < depth; level++) {
        final internal = _pathNodes[level] as _InternalNode<K>;
        internal.counts[_pathIndices[level]]++;
      }
      _clearPath(depth);
      _length++;
      _modCount++;
      return null;
    }

    // Leaf transiently has _capacity (64) entries; split evenly into 32 + 32.
    final newRight = _LeafNode<K, V>();
    final rKeys = newRight.keys;
    final rValues = newRight.values;
    for (var i = _minFill; i < _capacity; i++) {
      final dst = i - _minFill;
      rKeys[dst] = keys[i];
      rValues[dst] = values[i];
      keys[i] = null;
      values[i] = null;
    }
    leaf.count = _minFill;
    newRight.count = _minFill;
    newRight.next = leaf.next;
    leaf.next = newRight;
    if (identical(leaf, _tail)) {
      _tail = newRight;
    }

    _propagateSplitUp(
      depth,
      rKeys[0] as K,
      newRight,
      _minFill,
      _minFill,
    );
    _length++;
    _modCount++;
    return null;
  }

  /// Not part of public API
  V? delete(K key) {
    if (_length == 0) return null;

    final depth = _height - 1;
    final _LeafNode<K, V> leaf;
    final int idx;
    try {
      leaf = _findLeafWithPath(key);
      idx = _findInLeaf(leaf, key);
    } catch (_) {
      _clearPath(depth);
      rethrow;
    }
    if (idx < 0) {
      _clearPath(depth);
      return null;
    }

    final oldValue = leaf.values[idx];
    leaf.removeAt(idx);
    _length--;
    _modCount++;

    if (depth > 0) {
      for (var level = 0; level < depth; level++) {
        final internal = _pathNodes[level] as _InternalNode<K>;
        internal.counts[_pathIndices[level]]--;
      }
      if (leaf.count < _minFill) {
        _rebalanceLeaf(leaf, depth);
      }
      _clearPath(depth);
    }

    return oldValue;
  }

  /// Not part of public API
  void clear() {
    final leaf = _LeafNode<K, V>();
    _root = leaf;
    _head = leaf;
    _tail = leaf;
    _height = 1;
    _length = 0;
    _pathNodes.fillRange(0, _maxHeight, null);
  }

  int _findChildIndex(_InternalNode<K> node, K key) {
    final keys = node.keys;
    var lo = 0;
    var hi = node.count - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_comparator(key, keys[mid] as K) < 0) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    return lo;
  }

  int _findInLeaf(_LeafNode<K, V> leaf, K key) {
    final keys = leaf.keys;
    var lo = 0;
    var hi = leaf.count - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final cmp = _comparator(key, keys[mid] as K);
      if (cmp > 0) {
        lo = mid + 1;
      } else if (cmp < 0) {
        hi = mid - 1;
      } else {
        return mid;
      }
    }
    return -(lo + 1);
  }

  _LeafNode<K, V> _findLeaf(K key) {
    var node = _root;
    for (var level = 0; level < _height - 1; level++) {
      final internal = node as _InternalNode<K>;
      node = internal.children[_findChildIndex(internal, key)] as Object;
    }
    return node as _LeafNode<K, V>;
  }

  _LeafNode<K, V> _findLeafWithPath(K key) {
    var node = _root;
    for (var level = 0; level < _height - 1; level++) {
      final internal = node as _InternalNode<K>;
      final childIdx = _findChildIndex(internal, key);
      _pathNodes[level] = internal;
      _pathIndices[level] = childIdx;
      node = internal.children[childIdx] as Object;
    }
    return node as _LeafNode<K, V>;
  }

  (_LeafNode<K, V>, int) _locateAt(int index) {
    RangeError.checkValidIndex(index, this, 'index', _length);
    var remaining = index;
    var node = _root;
    for (var level = 0; level < _height - 1; level++) {
      final internal = node as _InternalNode<K>;
      final counts = internal.counts;
      final count = internal.count;
      var i = 0;
      while (i < count - 1) {
        final c = counts[i];
        if (remaining < c) break;
        remaining -= c;
        i++;
      }
      node = internal.children[i] as Object;
    }
    return (node as _LeafNode<K, V>, remaining);
  }

  void _clearPath(int depth) {
    for (var i = 0; i < depth; i++) {
      _pathNodes[i] = null;
    }
  }

  @pragma('vm:prefer-inline')
  @pragma('dart2js:tryInline')
  void _incrementRightSpine() {
    var node = _root;
    for (var level = 0; level < _height - 1; level++) {
      final internal = node as _InternalNode<K>;
      final last = internal.count - 1;
      internal.counts[last]++;
      node = internal.children[last] as Object;
    }
  }

  void _insertTailLeaf(K sepKey, _LeafNode<K, V> newTail) {
    var node = _root;
    final depth = _height - 1;
    for (var level = 0; level < depth; level++) {
      final internal = node as _InternalNode<K>;
      final last = internal.count - 1;
      _pathNodes[level] = internal;
      _pathIndices[level] = last;
      node = internal.children[last] as Object;
    }
    _propagateSplitUp(depth, sepKey, newTail, _maxEntries, 1);
  }

  void _propagateSplitUp(
    int depth,
    K sepKey,
    Object rightChild,
    int leftNewCount,
    int rightNewCount,
  ) {
    var currentSep = sepKey;
    var currentRight = rightChild;
    var currentLeftCount = leftNewCount;
    var currentRightCount = rightNewCount;

    for (var level = depth - 1; level >= 0; level--) {
      final node = _pathNodes[level] as _InternalNode<K>;
      final idx = _pathIndices[level];
      final keys = node.keys;
      final children = node.children;
      final counts = node.counts;

      counts[idx] = currentLeftCount;

      final insertChildPos = idx + 1;
      for (var i = node.count - 1; i > idx; i--) {
        keys[i] = keys[i - 1];
      }
      for (var i = node.count; i > insertChildPos; i--) {
        children[i] = children[i - 1];
        counts[i] = counts[i - 1];
      }
      keys[idx] = currentSep;
      children[insertChildPos] = currentRight;
      counts[insertChildPos] = currentRightCount;
      node.count++;

      if (node.count < _capacity) {
        for (var up = level - 1; up >= 0; up--) {
          final ancestor = _pathNodes[up] as _InternalNode<K>;
          ancestor.counts[_pathIndices[up]]++;
        }
        _clearPath(depth);
        return;
      }

      // Internal node transiently has _capacity (64) children; split 32 + 32.
      final (promoted, newRight, leftTotal, rightTotal) = node.split();
      currentSep = promoted;
      currentRight = newRight;
      currentLeftCount = leftTotal;
      currentRightCount = rightTotal;
    }

    final newRoot = _InternalNode<K>();
    newRoot.keys[0] = currentSep;
    newRoot.children[0] = _root;
    newRoot.children[1] = currentRight;
    newRoot.counts[0] = currentLeftCount;
    newRoot.counts[1] = currentRightCount;
    newRoot.count = 2;
    _root = newRoot;
    _height++;
    _clearPath(depth);
  }

  void _rebalanceLeaf(_LeafNode<K, V> leaf, int depth) {
    final parent = _pathNodes[depth - 1] as _InternalNode<K>;
    final childIdx = _pathIndices[depth - 1];

    final int leftIdx;
    final _LeafNode<K, V> left;
    final _LeafNode<K, V> right;
    if (childIdx > 0) {
      leftIdx = childIdx - 1;
      left = parent.children[leftIdx] as _LeafNode<K, V>;
      if (left.count > _minFill) {
        leaf.borrowFromLeft(left);
        parent.keys[leftIdx] = leaf.keys[0];
        parent.counts[leftIdx]--;
        parent.counts[childIdx]++;
        return;
      }
      right = leaf;
    } else {
      leftIdx = 0;
      left = leaf;
      right = parent.children[1] as _LeafNode<K, V>;
      if (right.count > _minFill) {
        leaf.borrowFromRight(right);
        parent.keys[0] = right.keys[0];
        parent.counts[0]++;
        parent.counts[1]--;
        return;
      }
    }

    left.mergeWithRight(right);
    if (identical(right, _tail)) {
      _tail = left;
    }
    parent.counts[leftIdx] += parent.counts[leftIdx + 1];
    parent.removeChildAt(leftIdx + 1);
    _rebalanceInternal(depth - 1);
  }

  void _rebalanceInternal(int startLevel) {
    for (var level = startLevel; level >= 0; level--) {
      final node = _pathNodes[level] as _InternalNode<K>;
      if (level == 0) {
        if (node.count == 1) {
          _root = node.children[0] as Object;
          node.children[0] = null;
          node.counts[0] = 0;
          _height--;
        }
        return;
      }

      if (node.count >= _minFill) {
        return;
      }

      final parent = _pathNodes[level - 1] as _InternalNode<K>;
      final childIdx = _pathIndices[level - 1];

      final int leftIdx;
      final _InternalNode<K> left;
      final _InternalNode<K> right;
      if (childIdx > 0) {
        leftIdx = childIdx - 1;
        left = parent.children[leftIdx] as _InternalNode<K>;
        if (left.count > _minFill) {
          final (movedKey, movedCount) =
              node.borrowFromLeft(left, parent.keys[leftIdx] as K);
          parent.keys[leftIdx] = movedKey;
          parent.counts[leftIdx] -= movedCount;
          parent.counts[childIdx] += movedCount;
          return;
        }
        right = node;
      } else {
        leftIdx = 0;
        left = node;
        right = parent.children[1] as _InternalNode<K>;
        if (right.count > _minFill) {
          final (movedKey, movedCount) =
              node.borrowFromRight(right, parent.keys[0] as K);
          parent.keys[0] = movedKey;
          parent.counts[0] += movedCount;
          parent.counts[1] -= movedCount;
          return;
        }
      }

      left.mergeWithRight(parent.keys[leftIdx] as K, right);
      parent.counts[leftIdx] += parent.counts[leftIdx + 1];
      parent.removeChildAt(leftIdx + 1);
    }
  }

  /// Not part of public API
  @visibleForTesting
  ({
    int height,
    int length,
    Object root,
    Object head,
    Object tail,
    List<Object?> pathNodes,
    ({
      bool isLeaf,
      int count,
      List<K?> keys,
      List<Object?>? children,
      List<int>? counts,
      List<V?>? values,
      Object? next,
    })
        Function(Object node) inspect,
  }) debugSnapshot() => (
        height: _height,
        length: _length,
        root: _root,
        head: _head,
        tail: _tail,
        pathNodes: _pathNodes,
        inspect: (node) {
          if (node is _InternalNode<K>) {
            return (
              isLeaf: false,
              count: node.count,
              keys: node.keys,
              children: node.children,
              counts: node.counts,
              values: null,
              next: null,
            );
          }
          final leaf = node as _LeafNode<K, V>;
          return (
            isLeaf: true,
            count: leaf.count,
            keys: leaf.keys,
            children: null,
            counts: null,
            values: leaf.values,
            next: leaf.next,
          );
        },
      );
}

/// Iterates leaf entries in key order while tolerating concurrent mutation.
///
/// Iteration is commonly interleaved with writes (for example
/// `for (final key in box.keys) await box.delete(key);`). Inserts and deletes
/// shift entries within leaves and merge or split leaves, so a raw
/// (leaf, index) cursor would skip, repeat, or stop early. Whenever the tree's
/// structure changed since the last step, the cursor is re-seeked to the first
/// entry after the last yielded key in O(log n).
abstract class _LeafIterator<K, V, E> implements Iterator<E> {
  final BPlusTree<K, V> _tree;
  int _modCount;

  _LeafNode<K, V>? _nextLeaf;
  int _nextIndex;

  /// Key to resume from if the tree changed before the next step.
  K? _seekKey;

  /// Whether [_seekKey] itself should be yielded when resuming.
  bool _seekInclusive;

  /// Whether [_seekKey] is set.
  bool _hasSeekKey;

  var _hasCurrent = false;
  _LeafNode<K, V>? _currentLeaf;
  var _currentIndex = 0;
  K? _currentKey;
  V? _currentValue;

  _LeafIterator(this._tree, this._nextLeaf, this._nextIndex)
      : _modCount = _tree._modCount - 1,
        _seekInclusive = false,
        _hasSeekKey = false;

  _LeafIterator.fromKey(this._tree, K startKey)
      : _modCount = _tree._modCount,
        _nextIndex = 0,
        _seekKey = startKey,
        _seekInclusive = true,
        _hasSeekKey = true {
    final (leaf, index) = _tree._seek(startKey, inclusive: true);
    _nextLeaf = leaf;
    _nextIndex = index;
  }

  @override
  bool moveNext() {
    var leaf = _nextLeaf;
    if (leaf == null) {
      _clearCurrent();
      return false;
    }
    var idx = _nextIndex;

    final modCount = _tree._modCount;
    if (_modCount != modCount) {
      _modCount = modCount;
      if (_hasSeekKey) {
        (leaf, idx) = _tree._seek(_seekKey as K, inclusive: _seekInclusive);
      } else {
        leaf = _tree._head;
        idx = 0;
      }
    }

    _LeafNode<K, V>? current = leaf;
    while (current != null && idx >= current.count) {
      current = current.next;
      idx = 0;
    }
    if (current == null) {
      _nextLeaf = null;
      _seekKey = null;
      _hasSeekKey = false;
      _clearCurrent();
      return false;
    }

    final key = current.keys[idx] as K;
    _hasCurrent = true;
    _currentLeaf = current;
    _currentIndex = idx;
    _currentKey = key;
    _currentValue = current.values[idx];
    _seekKey = key;
    _seekInclusive = false;
    _hasSeekKey = true;
    _nextLeaf = current;
    _nextIndex = idx + 1;
    return true;
  }

  void _clearCurrent() {
    _hasCurrent = false;
    _currentLeaf = null;
    _currentKey = null;
    _currentValue = null;
  }
}

class _BPlusKeyIterator<K, V> extends _LeafIterator<K, V, K> {
  _BPlusKeyIterator(BPlusTree<K, V> tree) : super(tree, tree._head, 0);

  @override
  K get current {
    if (!_hasCurrent) throw StateError('No current element');
    return _currentKey as K;
  }
}

class _BPlusValueIterator<K, V> extends _LeafIterator<K, V, V> {
  _BPlusValueIterator(BPlusTree<K, V> tree) : super(tree, tree._head, 0);

  _BPlusValueIterator.fromKey(super.tree, super.startKey) : super.fromKey();

  @override
  V get current {
    if (!_hasCurrent) throw StateError('No current element');
    // While the structure is unchanged the slot still holds this entry, so
    // read it live to reflect in-place overwrites. Otherwise the entry may
    // have moved or been deleted, so return the value captured at moveNext.
    final leaf = _currentLeaf;
    if (leaf != null && _modCount == _tree._modCount) {
      return leaf.values[_currentIndex] as V;
    }
    return _currentValue as V;
  }
}

@immutable
abstract class _BPlusIterable<K, V, E> extends IterableBase<E> {
  final BPlusTree<K, V> _tree;

  const _BPlusIterable(this._tree);
}

@immutable
abstract class _BPlusFullIterable<K, V, E> extends _BPlusIterable<K, V, E> {
  const _BPlusFullIterable(super.tree);

  @override
  int get length => _tree._length;

  @override
  bool get isEmpty => _tree._length == 0;

  @override
  bool get isNotEmpty => _tree._length > 0;
}

@immutable
class _BPlusKeyIterable<K, V> extends _BPlusFullIterable<K, V, K> {
  const _BPlusKeyIterable(super.tree);

  @override
  Iterator<K> get iterator => _BPlusKeyIterator<K, V>(_tree);
}

@immutable
class _BPlusValueIterable<K, V> extends _BPlusFullIterable<K, V, V> {
  const _BPlusValueIterable(super.tree);

  @override
  Iterator<V> get iterator => _BPlusValueIterator<K, V>(_tree);
}

@immutable
class _BPlusValuesFromIterable<K, V> extends _BPlusIterable<K, V, V> {
  final K _startKey;

  const _BPlusValuesFromIterable(super.tree, this._startKey);

  @override
  Iterator<V> get iterator =>
      _BPlusValueIterator<K, V>.fromKey(_tree, _startKey);
}
