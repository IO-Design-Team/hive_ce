import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/connect/hive_connect.dart';
import 'package:hive_ce/src/connect/hive_connect_api.dart';
import 'package:hive_ce/src/connect/inspectable_box.dart';
import 'package:hive_ce/src/isolate/isolate_transfer.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/impl/isolated_hive_impl_vm.dart';
import 'package:isolate_channel/isolate_channel.dart';

/// Isolated implementation of [BoxBase]
///
/// Most methods are async due to isolate communication
abstract class IsolatedBoxBaseImpl<E>
    implements IsolatedBoxBase<E>, InspectableBox {
  final IsolatedHiveImpl _hive;
  final HiveCipher? _cipher;
  final IsolateMethodChannel _channel;
  final IsolateEventChannel _eventChannel;
  Stream<BoxEvent>? _stream;

  var _open = true;
  String? _closedPath;

  /// Constructor
  IsolatedBoxBaseImpl(
    this._hive,
    this.name,
    this._cipher,
    IsolateConnection connection,
    this._channel,
  ) : _eventChannel = IsolateEventChannel('box_$name', connection);

  /// Not part of public API
  Type get valueType => E;

  @override
  final String name;

  @override
  bool get isOpen => _open;

  @override
  Future<String?> get path => _channel.invokeMethod('path', {'name': name});

  @override
  Future<List> get keys => _channel.invokeMethod('keys', {'name': name});

  @override
  Future<int> get length => _channel.invokeMethod('length', {'name': name});

  @override
  Future<bool> get isEmpty => _channel.invokeMethod('isEmpty', {'name': name});

  @override
  Future<bool> get isNotEmpty =>
      _channel.invokeMethod('isNotEmpty', {'name': name});

  @override
  Future keyAt(int index) =>
      _channel.invokeMethod('keyAt', {'name': name, 'index': index});

  @override
  Stream<BoxEvent> watch({dynamic key}) {
    final stream = _stream ??= _eventChannel
        .receiveBroadcastStream(
          identityHashCode(this),
          (event) => BoxEvent(
            event['key'],
            _readValue(event['value']),
            event['deleted'],
          ),
        )
        .cast<BoxEvent>();
    return key == null ? stream : stream.where((event) => event.key == key);
  }

  @override
  Future<bool> containsKey(dynamic key) =>
      _channel.invokeMethod('containsKey', {'name': name, 'key': key});

  @override
  Future<void> put(dynamic key, E value) => _channel.invokeMethod(
        'put',
        {'name': name, 'key': key, 'value': _writeValue(value)},
      );

  @override
  Future<void> putAt(int index, E value) => _channel.invokeMethod(
        'putAt',
        {'name': name, 'index': index, 'value': _writeValue(value)},
      );

  @override
  Future<void> putAll(Map<dynamic, E> entries) => _channel.invokeMethod(
        'putAll',
        {
          'name': name,
          'keys': entries.keys.toList(growable: false),
          'values': _writeValues(entries.values),
        },
      );

  @override
  Future<int> add(E value) =>
      _channel.invokeMethod('add', {'name': name, 'value': _writeValue(value)});

  @override
  Future<List<int>> addAll(Iterable<E> values) => _channel.invokeMethod(
        'addAll',
        {'name': name, 'values': _writeValues(values)},
      );

  @override
  Future<void> delete(dynamic key) =>
      _channel.invokeMethod('delete', {'name': name, 'key': key});

  @override
  Future<void> deleteAt(int index) =>
      _channel.invokeMethod('deleteAt', {'name': name, 'index': index});

  @override
  Future<void> deleteAll(Iterable keys) =>
      _channel.invokeMethod('deleteAll', {'name': name, 'keys': keys.toList()});

  @override
  Future<void> compact() => _channel.invokeMethod('compact', {'name': name});

  @override
  Future<int> clear() => _channel.invokeMethod('clear', {'name': name});

  @override
  Future<void> close() async {
    if (!_open) return;
    _closedPath = await _channel.invokeMethod<String?>('close', {'name': name});
    _open = false;
    await _hive.unregisterBox(name);
    HiveConnect.unregisterBox(this);
  }

  @override
  Future<void> deleteFromDisk() async {
    if (_open) {
      _open = false;
      await _channel.invokeMethod('deleteFromDisk', {'name': name});
      await _hive.unregisterBox(name);
      HiveConnect.unregisterBox(this);
    } else if (_closedPath case final path?) {
      await _hive.deleteClosedBox(name, path);
      _closedPath = null;
    }
  }

  @override
  Future<void> flush() => _channel.invokeMethod('flush', {'name': name});

  @override
  Future<E?> get(dynamic key, {E? defaultValue}) async {
    final result =
        await _channel.invokeMethod('get', {'name': name, 'key': key});
    if (result == null) return defaultValue;
    return _readValue(result);
  }

  @override
  Future<E?> getAt(int index) async {
    final bytes =
        await _channel.invokeMethod('getAt', {'name': name, 'index': index});
    return _readValue(bytes);
  }

  Object _writeValue(E value) {
    final writer = _hive.writer.acquire();
    try {
      if (_cipher != null) {
        writer.writeEncrypted(value, _cipher);
      } else {
        writer.write(value);
      }
      return wrapBytes(writer.toBytes());
    } finally {
      _hive.writer.release(writer);
    }
  }

  Object _writeValues(Iterable<E> values) {
    final writer = _hive.writer.acquire();
    try {
      for (final value in values) {
        writer.writeLengthPrefixed(value, cipher: _cipher);
      }
      return wrapBytes(writer.toBytes());
    } finally {
      _hive.writer.release(writer);
    }
  }

  E? _readValue(dynamic bytes) {
    if (bytes == null) return null;
    final reader = BinaryReaderImpl(unwrapBytes(bytes), _hive);
    final E? value;
    if (_cipher != null) {
      value = reader.readEncrypted(_cipher);
    } else {
      value = reader.read();
    }
    return value;
  }

  @override
  TypeRegistry get typeRegistry => _hive;

  @override
  Future<Iterable<InspectorFrame>> getFrames() async {
    final result =
        await _channel.invokeListMethod<Map>('getFrames', {'name': name});
    return result
        .map((e) => e.cast<String, dynamic>())
        .map(InspectorFrame.fromJson)
        .map((e) => e.copyWith(value: _readValue(e.value as Uint8List?)));
  }
}

/// Isolated implementation of [Box]
class IsolatedBoxImpl<E> extends IsolatedBoxBaseImpl<E>
    implements IsolatedBox<E> {
  /// Constructor
  IsolatedBoxImpl(
    super._registry,
    super.name,
    super._cipher,
    super.connection,
    super._channel,
  );

  @override
  final lazy = false;

  List<E> _unpackValues(TransferableTypedData? packed) {
    if (packed == null) return List<E>.empty();
    final buffer = packed.materialize();
    final count = buffer.asUint32List(0, 1)[0];
    final lengths = buffer.asUint32List(4, count);
    final reader = BinaryReaderImpl(
      buffer.asUint8List((count + 1) * 4),
      _hive,
    );
    return List<E>.generate(
      count,
      (i) => reader.readValue(lengths[i], cipher: _cipher) as E,
      growable: false,
    );
  }

  @override
  Future<Iterable<E>> get values async {
    final bytes = await _channel.invokeMethod<TransferableTypedData?>(
      'values',
      {'name': name},
    );
    return _unpackValues(bytes);
  }

  @override
  Future<Iterable<E>> valuesBetween({dynamic startKey, dynamic endKey}) async {
    final bytes = await _channel.invokeMethod<TransferableTypedData?>(
      'valuesBetween',
      {'name': name, 'startKey': startKey, 'endKey': endKey},
    );
    return _unpackValues(bytes);
  }

  @override
  Future<Map<dynamic, E>> toMap() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'toMap',
      {'name': name},
    );
    return Map<dynamic, E>.fromIterables(
      result['keys'] as List,
      _unpackValues(result['values'] as TransferableTypedData?),
    );
  }
}

/// Isolated implementation of [LazyBoxBase]
class IsolatedLazyBoxImpl<E> extends IsolatedBoxBaseImpl<E>
    implements IsolatedLazyBox<E> {
  /// Constructor
  IsolatedLazyBoxImpl(
    super._registry,
    super.name,
    super._cipher,
    super.connection,
    super._channel,
  );

  @override
  final lazy = true;
}
