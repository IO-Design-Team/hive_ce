import 'dart:async';
import 'dart:convert';

import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator/src/helper/helper.dart';
import 'package:hive_ce_generator/src/model/hive_schema.dart';
import 'package:hive_ce_generator/src/model/revived_generate_adapter.dart';
import 'package:hive_ce_generator/src/generator/type_adapter_generator.dart';
import 'package:source_gen/source_gen.dart';
import 'package:yaml/yaml.dart';

/// Builder that generates Hive adapters from a GenerateAdapters annotation
class AdaptersGenerator extends GeneratorForAnnotation<GenerateAdapters> {
  /// Creates an [AdaptersGenerator]
  const AdaptersGenerator() : super(inPackage: 'hive_ce');
  @override
  Future<String> generateForAnnotatedDirective(
    ElementDirective directive,
    ConstantReader annotation,
    BuildStep buildStep,
  ) =>
      _generate(annotation, buildStep);

  @override
  Future<String> generateForAnnotatedElement(
    Element element,
    ConstantReader annotation,
    BuildStep buildStep,
  ) =>
      _generate(annotation, buildStep);

  Future<String> _generate(
    ConstantReader annotation,
    BuildStep buildStep,
  ) async {
    final library = await buildStep.inputLibrary;
    final revived = RevivedGenerateAdapters(annotation);

    final schemaAsset = buildStep.inputId.changeExtension('.g.yaml');
    final HiveSchema schema;
    if (await buildStep.canRead(schemaAsset)) {
      final schemaContent = await buildStep.readAsString(schemaAsset);
      final parsed = loadYaml(schemaContent);
      if (parsed == null) {
        schema = HiveSchema(nextTypeId: revived.firstTypeId, types: {});
      } else if (parsed is! Map) {
        throw HiveError('Invalid schema: expected a YAML mapping.');
      } else {
        final rawJson =
            (jsonDecode(jsonEncode(parsed)) as Map).cast<String, dynamic>();
        rawJson['types'] ??= <String, dynamic>{};
        final typesMap = (rawJson['types'] as Map).cast<String, dynamic>();
        for (final entry in typesMap.entries) {
          if (entry.value is Map) {
            (entry.value as Map)['fields'] ??= <String, dynamic>{};
          }
        }
        schema = HiveSchema.fromJson(rawJson);
      }
    } else {
      schema = HiveSchema(nextTypeId: revived.firstTypeId, types: {});
    }
    _validateSchema(schema);

    int schemaTypeId(RevivedAdapterSpec spec) {
      final name = spec.type.element?.displayName;
      final type = schema.types[name];
      if (type == null) throw 'Missing schema type: $name';
      return type.typeId;
    }

    // Sort existing types by type ID
    final existingSpecs = revived.specs
        .where(
          (spec) => schema.types.containsKey(spec.type.element?.displayName),
        )
        .toList()
      ..sort((a, b) => schemaTypeId(a).compareTo(schemaTypeId(b)));

    // Maintain order of new types
    final newSpecs = revived.specs
        .where(
          (spec) => !schema.types.containsKey(spec.type.element?.displayName),
        )
        .toList();

    var typeId = schema.nextTypeId - 1;
    int generateTypeId() {
      do {
        typeId++;
      } while (revived.reservedTypeIds.contains(typeId));
      return typeId;
    }

    final newTypes = <String, HiveSchemaType>{};
    final content = StringBuffer();
    for (final spec in existingSpecs + newSpecs) {
      final element = spec.type.element;
      if (element == null) {
        throw 'AdapterSpec type has no element: ${spec.type}';
      }
      final typeKey = element.displayName;
      if (newTypes.containsKey(typeKey)) {
        throw InvalidGenerationSourceError(
          'Duplicate AdapterSpec for type "$typeKey".',
          element: element,
        );
      }

      final schemaType = schema.types[typeKey] ??
          HiveSchemaType(
            typeId: generateTypeId(),
            nextIndex: 0,
            fields: {},
          );
      final result = TypeAdapterGenerator.generateTypeAdapter(
        element: element,
        library: library,
        typeId: schemaType.typeId,
        schema: schemaType,
        ignoredFields: spec.ignoredFields,
        converters: revived.converters,
      );

      content.write(result.content);
      newTypes[typeKey] = result.schema;
    }

    // Do not output the schema file through the buildStep since conflicting
    // output handling will delete it before this generator runs
    // Not the safest thing to do, but there doesn't seem to be a better way
    buildStep.forceWriteAsString(
      schemaAsset,
      writeSchema(HiveSchema(nextTypeId: typeId + 1, types: newTypes)),
    );

    return content.toString();
  }

  void _validateSchema(HiveSchema schema) {
    void invalidSchema(String message) {
      throw HiveError('Invalid schema: $message');
    }

    final typeIds = <int>{};
    for (final type in schema.types.values) {
      final typeId = type.typeId;
      if (typeIds.contains(typeId)) {
        invalidSchema('Duplicate type ID $typeId');
      }
      typeIds.add(typeId);

      final fieldIndices = <int>{};
      for (final field in type.fields.values) {
        final index = field.index;
        if (fieldIndices.contains(index)) {
          invalidSchema('Duplicate field index $index for type ID $typeId');
        }
        fieldIndices.add(index);
      }

      final sortedIndices = fieldIndices.toList()..sort();
      final lastIndex = sortedIndices.lastOrNull ?? -1;
      if (lastIndex >= type.nextIndex) {
        invalidSchema('Next index is invalid for type ID $typeId');
      }
    }

    final sortedTypeIds = typeIds.toList()..sort();
    final lastTypeId = sortedTypeIds.lastOrNull ?? -1;
    if (lastTypeId >= schema.nextTypeId) {
      invalidSchema('Next type ID is invalid');
    }
  }
}
