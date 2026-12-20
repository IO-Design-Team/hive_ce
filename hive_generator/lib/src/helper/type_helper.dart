import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:source_gen/source_gen.dart';
import 'package:hive_ce_generator/src/helper/source_helper.dart';

/// Resolve references in the library that owns the generated part.
extension GeneratedReferences on LibraryElement {
  /// Qualify [reference] with the import prefix for its defining library.
  String qualify(String reference, LibraryElement? origin) {
    final name = reference.split('.').first;
    if (firstFragment.scope.lookup(name).getter?.library == origin) {
      return reference;
    }
    for (final prefix in firstFragment.prefixes) {
      if (prefix.scope.lookup(name).getter?.library == origin) {
        return '${prefix.name}.$reference';
      }
    }
    return reference;
  }
}

/// Render an annotation constant in [library].
String constantToString(
  DartObject? object,
  LibraryElement library, [
  List<String> typeInformation = const [],
]) {
  if (object == null || object.isNull) return 'null';
  final reader = ConstantReader(object);
  return reader.isLiteral
      ? literalToString(object, library, typeInformation)
      : revivableToString(object, library, typeInformation: typeInformation);
}

/// Recreate a constant using the specialized [typeName] when supplied.
String revivableToString(
  DartObject object,
  LibraryElement library, {
  List<String> typeInformation = const [],
  String? typeName,
}) {
  final reader = ConstantReader(object);
  final revivable = reader.revive();
  final origin = object.type?.element?.library;

  if (revivable.source.fragment.isEmpty) {
    return library.qualify(revivable.accessor, origin);
  } else {
    // Classes
    final nextTypeInformation = [...typeInformation, '$object'];
    final ctor = revivable.accessor.isEmpty ? '' : '.${revivable.accessor}';
    final arguments = <String>[
      for (final arg in revivable.positionalArguments)
        constantToString(arg, library, nextTypeInformation),
      for (final kv in revivable.namedArguments.entries)
        '${kv.key}: ${constantToString(kv.value, library, nextTypeInformation)}',
    ];

    final name = typeName ?? library.qualify(revivable.source.fragment, origin);
    return 'const $name$ctor(${arguments.join(', ')})';
  }
}

// The code below is based on code from https://github.com/google/json_serializable.dart/blob/df60c2a95c4c0054d6ab785849937d7f5ade39fe/json_serializable/lib/src/json_key_utils.dart#L43

/// TODO: Document this!
String literalToString(
  DartObject object,
  LibraryElement library,
  List<String> typeInformation,
) {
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
        .map((it) => constantToString(it, library, listTypeInformation))
        .join(', ');
    return '[$listItems]';
  }

  if (reader.isSet) {
    final setTypeInformation = [...typeInformation, 'Set'];
    final setItems = reader.setValue
        .map((it) => constantToString(it, library, setTypeInformation))
        .join(', ');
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
        ..write(constantToString(key, library, mapTypeInformation))
        ..write(': ')
        ..write(constantToString(value, library, mapTypeInformation));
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

/// TODO: Document this!
Never throwUnsupported(String message) =>
    throw InvalidGenerationSourceError('Error with `@HiveField`. $message');
