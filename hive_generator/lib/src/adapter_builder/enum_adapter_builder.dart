import 'package:analyzer/dart/element/element.dart';
import 'package:hive_ce_generator/src/adapter_builder/adapter_builder.dart';

/// Generates `read` and `write` method bodies for enum `TypeAdapter`s
class EnumAdapterBuilder extends AdapterBuilder {
  /// Creates an [EnumAdapterBuilder] for [cls]
  const EnumAdapterBuilder(super.cls, super.getters);

  @override
  String buildRead() {
    if (getters.isEmpty) {
      throw '${cls.displayName} does not have any enum value.';
    }

    final code = StringBuffer();
    code.writeln('switch (reader.readByte()) {');

    for (final field in getters) {
      code.writeln('''
        case ${field.index}:
          return ${cls.displayName}.${field.name};''');
    }

    final defaultField = getters.firstWhere(
      (it) => it.annotationDefault?.toBoolValue() == true,
      orElse: () => getters.first,
    );
    code.writeln('''
      default:
        return ${cls.displayName}.${defaultField.name};
      }''');

    return code.toString();
  }

  @override
  String buildWrite() {
    final code = StringBuffer();
    code.writeln('switch (obj) {');

    for (final field in getters) {
      code.writeln('''
        case ${cls.displayName}.${field.name}:
          writer.writeByte(${field.index});''');
    }

    if (cls case final EnumElement enumCls
        when getters.length < enumCls.constants.length) {
      code.writeln('''
        default:
          throw HiveError('Unsupported enum value: \$obj');''');
    }

    code.writeln('}');

    return code.toString();
  }
}
