import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:source_gen/source_gen.dart';
import 'package:hive_ce_generator/src/helper/source_helper.dart';

/// Convert a constant to Dart source code
String constantToString(
  DartObject? object, {
  String? typeName,
  String Function(InterfaceType)? prefix,
  List<String> typeInformation = const [],
}) {
  if (object == null || object.isNull) return 'null';
  final reader = ConstantReader(object);
  if (reader.isLiteral) {
    return literalToString(object, typeInformation, prefix: prefix);
  }
  if (reader.isSymbol || reader.isType || object.type is FunctionType) {
    return literalToString(object, typeInformation, prefix: prefix);
  }

  final revived = reader.revive();
  final type = object.type;
  final qualifier = type is InterfaceType ? prefix?.call(type) ?? '' : '';
  if (revived.source.fragment.isEmpty) return '$qualifier${revived.accessor}';

  final name = typeName ?? '$qualifier${revived.source.fragment}';
  final ctor = revived.accessor.isEmpty ? '' : '.${revived.accessor}';
  final path = [...typeInformation, '$object'];
  String argument(DartObject? arg) =>
      constantToString(arg, prefix: prefix, typeInformation: path);
  final arguments = [
    ...revived.positionalArguments.map(argument),
    for (final kv in revived.namedArguments.entries)
      '${kv.key}: ${argument(kv.value)}',
  ];
  return 'const $name$ctor(${arguments.join(', ')})';
}

// The code below is based on code from https://github.com/google/json_serializable.dart/blob/df60c2a95c4c0054d6ab785849937d7f5ade39fe/json_serializable/lib/src/json_key_utils.dart#L43

/// Converts a literal [DartObject] to Dart source code
String literalToString(
  DartObject object,
  List<String> typeInformation, {
  String Function(InterfaceType)? prefix,
}) {
  final reader = ConstantReader(object);

  String? badType;
  if (reader.isSymbol) {
    badType = 'Symbol';
  } else if (reader.isType) {
    badType = 'Type';
  } else if (object.type is FunctionType) {
    badType = 'Function';
  } else if (!reader.isLiteral) {
    final element = object.type?.element;
    if (element == null) throwUnsupported('Unable to determine type.');
    badType = element.displayName;
  }

  if (badType != null) {
    badType = typeInformation.followedBy([badType]).join(' > ');
    throwUnsupported('`defaultValue` is `$badType`, it must be a literal.');
  }

  if (reader.isDouble || reader.isInt || reader.isString || reader.isBool) {
    final value = reader.literalValue;

    if (value is String) return escapeDartString(value);

    if (value is double) {
      if (value.isNaN) {
        return 'double.nan';
      }

      if (value.isInfinite) {
        if (value.isNegative) {
          return 'double.negativeInfinity';
        }
        return 'double.infinity';
      }
    }

    if (value is bool || value is num) return value.toString();
  }

  if (reader.isList) {
    final listTypeInformation = [...typeInformation, 'List'];
    final listItems = reader.listValue
        .map(
          (it) => constantToString(
            it,
            prefix: prefix,
            typeInformation: listTypeInformation,
          ),
        )
        .join(', ');
    return '[$listItems]';
  }

  if (reader.isSet) {
    final setTypeInformation = [...typeInformation, 'Set'];
    final setItems = reader.setValue
        .map(
          (it) => constantToString(
            it,
            prefix: prefix,
            typeInformation: setTypeInformation,
          ),
        )
        .join(', ');
    if (setItems.isEmpty) {
      return 'const <Never>{}';
    }
    return '{$setItems}';
  }

  if (reader.isMap) {
    final mapTypeInformation = [...typeInformation, 'Map'];
    final buffer = StringBuffer('{');

    var first = true;

    reader.mapValue.forEach((key, value) {
      if (first) {
        first = false;
      } else {
        buffer.writeln(',');
      }

      buffer
        ..write(
          constantToString(
            key,
            prefix: prefix,
            typeInformation: mapTypeInformation,
          ),
        )
        ..write(': ')
        ..write(
          constantToString(
            value,
            prefix: prefix,
            typeInformation: mapTypeInformation,
          ),
        );
    });

    buffer.write('}');

    return buffer.toString();
  }

  badType = typeInformation.followedBy(['$object']).join(' > ');
  throwUnsupported(
    'The provided value is not supported: $badType. '
    'This may be an error in package:hive_ce_generator. '
    'Please rerun your build with `--verbose` and file an issue.',
  );
}

/// Throws an [InvalidGenerationSourceError] for an unsupported `@HiveField`
Never throwUnsupported(String message) =>
    throw InvalidGenerationSourceError('Error with `@HiveField`. $message');
