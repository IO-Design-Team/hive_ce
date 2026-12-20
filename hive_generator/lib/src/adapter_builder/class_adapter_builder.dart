import 'dart:typed_data';

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:collection/collection.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator/src/adapter_builder/adapter_builder.dart';
import 'package:hive_ce_generator/src/helper/helper.dart';
import 'package:hive_ce_generator/src/helper/type_helper.dart';
import 'package:source_gen/source_gen.dart';

/// TODO: Document this!
class ClassAdapterBuilder extends AdapterBuilder {
  /// TODO: Document this!
  const ClassAdapterBuilder(
    super.cls,
    super.getters,
    super.setters,
    this._library,
    this._converters,
  );

  final LibraryElement _library;
  final List<DartObject> _converters;

  /// [TypeChecker] for [HiveList].
  final hiveListChecker =
      // HiveList is experimental but needs its own cast.
      // ignore: experimental_member_use
      const TypeChecker.typeNamed(HiveList, inPackage: 'hive_ce');

  /// [TypeChecker] for [Map].
  final mapChecker =
      const TypeChecker.typeNamed(Map, inPackage: 'core', inSdk: true);

  /// [TypeChecker] for [Set].
  final setChecker =
      const TypeChecker.typeNamed(Set, inPackage: 'core', inSdk: true);

  /// [TypeChecker] for [Iterable].
  final iterableChecker =
      const TypeChecker.typeNamed(Iterable, inPackage: 'core', inSdk: true);

  /// [TypeChecker] for [Uint8List].
  final uint8ListChecker = const TypeChecker.typeNamed(
    Uint8List,
    inPackage: 'typed_data',
    inSdk: true,
  );

  @override
  String buildRead() {
    final constr = getConstructor(cls);

    // The remaining fields to initialize.
    final fields = setters.toList();

    final returnCode = StringBuffer('return ${cls.displayName}(\n');
    final fieldIndices = <int>{};
    final checkPresence = <int>{};

    for (final param in constr.formalParameters) {
      var field = fields.firstWhereOrNull((it) => it.name == param.displayName);
      // Final fields
      field ??= getters.firstWhereOrNull((it) => it.name == param.displayName);
      if (field != null) {
        fieldIndices.add(field.index);
        if (param.isNamed) {
          returnCode.write('${param.displayName}: ');
        }
        returnCode.write(_value(param.type, field, checkPresence));
        returnCode.writeln(',');
        fields.remove(field);
      }
    }

    returnCode.writeln(')');

    // There may still be fields to initialize that were not in the constructor
    // as initializing formals. We do so using cascades.
    for (final field in fields) {
      fieldIndices.add(field.index);
      returnCode.write('..${field.name} = ');
      returnCode.writeln(_value(field.type, field, checkPresence));
    }

    returnCode.writeln(';');

    // Even with no fields to assign, serialized data may still contain legacy
    // fields (e.g. from removed or ignored fields). Drain them so subsequent
    // reads in the same stream are not corrupted.
    if (fieldIndices.isEmpty) {
      return '''
    final numOfFields = reader.readByte();
    for (var i = 0; i < numOfFields; i++) {
      reader
        ..readByte()
        ..read();
    }
    $returnCode''';
    }

    final sorted = fieldIndices.toList()..sort();
    final flags = checkPresence.map((i) => 'var hasField$i = false;\n').join();
    String readField(int i) {
      final mark = checkPresence.contains(i) ? 'hasField$i = true;' : '';
      return 'case $i: $mark field$i = reader.read();';
    }

    return '''
    final numOfFields = reader.readByte();
    dynamic ${sorted.map((i) => 'field$i').join(', ')};
    ${flags}for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        ${sorted.map(readField).join('\n')}
        default:
          reader.read();
      }
    }
    $returnCode''';
  }

  String _value(DartType type, AdapterField field, Set<int> checkPresence) {
    final variable = 'field${field.index}';
    final converted = _convert(field.type, variable, read: true);
    final types = _library.typeSystem;
    if (converted != null && !types.isAssignableTo(field.type, type)) {
      throw InvalidGenerationSourceError(
        'Cannot pass converted field ${field.name} of type ${field.type} '
        'to a $type parameter.',
        element: field.element,
      );
    }

    final annotationDefaultIsNull = field.annotationDefault?.isNull ?? true;
    final constructorDefaultIsNull = field.constructorDefault == null;

    final String? defaultValue;
    if (!annotationDefaultIsNull) {
      defaultValue = constantToString(field.annotationDefault, _library);
    } else if (!constructorDefaultIsNull) {
      defaultValue = field.constructorDefault;
    } else {
      defaultValue = null;
    }

    // A converter can encode a non-null value as null. Only absent fields
    // should use the constructor default or skip decoding an optional field.
    if (converted != null) {
      if (defaultValue == null && !converted.handlesNull) return converted.code;
      checkPresence.add(field.index);
      return 'hasField${field.index} ? ${converted.code} : ${defaultValue ?? 'null'}';
    }

    final value = _cast(type, variable);
    if (defaultValue == null) return value;
    return '$variable == null ? $defaultValue : $value';
  }

  String _typeName(DartType type) {
    if (type is! InterfaceType) return type.getDisplayString();
    var result =
        _library.qualify(type.element.displayName, type.element.library);
    if (type.typeArguments.isNotEmpty) {
      result += '<${type.typeArguments.map(_typeName).join(', ')}>';
    }
    return '$result${_suffixFromType(type)}';
  }

  String _local(String name) {
    while (_library.firstFragment.prefixes.any((p) => p.name == name)) {
      name += '_';
    }
    return name;
  }

  // A null result leaves the usual cast or write unchanged.
  ({String code, bool handlesNull})? _convert(
    DartType type,
    String value, {
    required bool read,
    Set<DartType> path = const {},
  }) {
    if (_converters.isEmpty) return null;
    if (path.contains(type)) {
      throw InvalidGenerationSourceError(
        'Cyclic Hive converter dependency: ${[...path, type].join(' -> ')}.',
        element: cls,
      );
    }

    final nonNullable = _library.typeSystem.promoteToNonNull(type);
    String? result;
    var handlesNull = false;
    for (final object in _converters) {
      final converter = (object.type as InterfaceType).forField(nonNullable);
      final [field, stored] = converter.hiveConverter.typeArguments;
      if (field != type && field != nonNullable) continue;
      if (result != null) {
        throw InvalidGenerationSourceError(
          'Multiple Hive converters match $type.',
          element: cls,
        );
      }

      if (field != type && _library.typeSystem.isNullable(stored)) {
        throw InvalidGenerationSourceError(
          'Cannot distinguish null from a converted $field stored as $stored. '
          'Use a non-nullable storage type or a converter for $type.',
          element: cls,
        );
      }
      final code =
          revivableToString(object, _library, typeName: _typeName(converter));
      final input = field == type ? value : _local('v');
      final source = read ? input : '$code.toHive($input)';
      final mapped = _map(stored, source, read, {...path, type});
      result = read
          ? '$code.fromHive(${mapped ?? _cast(stored, input)})'
          : mapped ?? source;
      if (field != type) {
        result = 'switch ($value) { null => null, final $input => $result }';
      } else {
        handlesNull = _library.typeSystem.isNullable(field);
      }
    }
    result ??= _map(type, value, read, path);
    return result == null ? null : (code: result, handlesNull: handlesNull);
  }

  // Only map a collection when one of its elements needs conversion.
  String? _map(DartType type, String value, bool read, Set<DartType> path) {
    if (type is! InterfaceType) return null;
    final args = type.typeArguments;
    final suffix = _suffixFromType(type);
    String? convert(DartType child, String name) =>
        _convert(child, name, read: read, path: path)?.code;
    String source(String kind) =>
        read ? '($value as $kind$suffix)$suffix' : '$value$suffix';

    if (type.isDartCoreMap) {
      final k = _local('k');
      final v = _local('v');
      final key = convert(args.first, k);
      final item = convert(args.last, v);
      if (key == null && item == null) return null;
      final keyCode = key ?? (read ? _cast(args.first, k) : k);
      final valueCode = item ?? (read ? _cast(args.last, v) : v);
      return '${source('Map')}.map(($k, $v) => MapEntry($keyCode, $valueCode))';
    }
    if (type.isDartCoreList || type.isDartCoreIterable || type.isDartCoreSet) {
      final e = _local('e');
      final item = convert(args.single, e);
      if (item == null) return null;
      final kind = type.isDartCoreSet ? 'Set' : 'List';
      return '${source(kind)}.map(($e) => $item).to$kind()';
    }
    return null;
  }

  String _cast(DartType type, String variable) {
    final suffix = _suffixFromType(type);
    if (hiveListChecker.isAssignableFromType(type)) {
      return '($variable as HiveList$suffix)$suffix.castHiveList()';
    } else if (setChecker.isAssignableFromType(type)) {
      return '($variable as Set$suffix)${_castIterable(type)}';
    } else if (iterableChecker.isAssignableFromType(type) &&
        !isUint8List(type)) {
      return '($variable as List$suffix)${_castIterable(type)}';
    } else if (mapChecker.isAssignableFromType(type)) {
      return '($variable as Map$suffix)${_castMap(type)}';
    } else if (type.isDartCoreInt) {
      return '($variable as num$suffix)$suffix.toInt()';
    } else if (type.isDartCoreDouble) {
      return '($variable as num$suffix)$suffix.toDouble()';
    } else {
      return '$variable as ${_typeName(type)}';
    }
  }

  /// TODO: Document this!
  bool isMapOrIterable(DartType type) {
    return iterableChecker.isAssignableFromType(type) ||
        mapChecker.isAssignableFromType(type);
  }

  /// TODO: Document this!
  bool isUint8List(DartType type) {
    return uint8ListChecker.isExactlyType(type);
  }

  String _castIterable(DartType type) {
    final paramType = type as ParameterizedType;
    final arg = paramType.typeArguments.first;
    final suffix = _suffixFromType(type);
    if (isMapOrIterable(arg) && !isUint8List(arg)) {
      var cast = '';
      // Using assignable because Set? is not exactly Set
      if (setChecker.isAssignableFromType(type)) {
        cast = '.toSet()';
        // Using assignable because Iterable? is not exactly Iterable
      } else if (iterableChecker.isAssignableFromType(type)) {
        cast = '.toList()';
      }

      final e = _local('e');
      return '$suffix.map(($e) => ${_cast(arg, e)})$cast';
    } else {
      return '$suffix.cast<${_typeName(arg)}>()';
    }
  }

  String _castMap(DartType type) {
    final paramType = type as ParameterizedType;
    final arg1 = paramType.typeArguments[0];
    final arg2 = paramType.typeArguments[1];
    final suffix = _suffixFromType(type);
    if (isMapOrIterable(arg1) || isMapOrIterable(arg2)) {
      final k = _local('k');
      final v = _local('v');
      return '$suffix.map((dynamic $k, dynamic $v)=>'
          'MapEntry(${_cast(arg1, k)},${_cast(arg2, v)}))';
    } else {
      return '$suffix.cast<${_typeName(arg1)}, ${_typeName(arg2)}>()';
    }
  }

  @override
  String buildWrite() {
    final code = StringBuffer();
    code.writeln('writer');
    // Only cascade when there are getters
    if (getters.isNotEmpty) code.write('.');
    code.writeln('.writeByte(${getters.length})');
    for (final field in getters) {
      final value = 'obj.${field.name}';
      code.writeln('''
      ..writeByte(${field.index})
      ..write(${_convert(field.type, value, read: false)?.code ?? value})''');
    }
    code.writeln(';');

    return code.toString();
  }
}

String _suffixFromType(DartType type) =>
    type.nullabilitySuffix == NullabilitySuffix.question ? '?' : '';

extension on InterfaceType {
  InterfaceType get hiveConverter {
    const checker = TypeChecker.typeNamed(HiveConverter, inPackage: 'hive_ce');
    return allSupertypes.singleWhere(checker.isExactlyType);
  }

  // Supply field arguments only for a converter registered at its bounds.
  InterfaceType forField(DartType field) {
    if (typeArguments.isEmpty ||
        field is! InterfaceType ||
        typeArguments.length != field.typeArguments.length) {
      return this;
    }

    final target = hiveConverter.typeArguments.first;
    final types = element.library.typeSystem;
    if (target.element != field.element || !types.isSubtypeOf(field, target)) {
      return this;
    }
    const suffix = NullabilitySuffix.none;
    final bounds = types.instantiateInterfaceToBounds(
      element: element,
      nullabilitySuffix: suffix,
    );
    if (this != bounds) return this;
    return element.instantiate(
      typeArguments: field.typeArguments,
      nullabilitySuffix: suffix,
    );
  }
}
