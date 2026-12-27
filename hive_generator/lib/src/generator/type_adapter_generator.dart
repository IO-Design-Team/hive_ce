import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator/src/adapter_builder/adapter_builder.dart';
import 'package:hive_ce_generator/src/adapter_builder/class_adapter_builder.dart';
import 'package:hive_ce_generator/src/adapter_builder/enum_adapter_builder.dart';
import 'package:hive_ce_generator/src/helper/helper.dart';
import 'package:hive_ce_generator/src/helper/type_helper.dart';
import 'package:hive_ce_generator/src/model/hive_schema.dart';
import 'package:source_gen/source_gen.dart';
import 'package:hive_ce_generator/src/helper/source_helper.dart';
import 'package:meta/meta.dart';

/// Generates [TypeAdapter] implementations for `@HiveType`-annotated types
class TypeAdapterGenerator extends GeneratorForAnnotation<HiveType> {
  @override
  Future<String> generateForAnnotatedElement(
    Element element,
    ConstantReader annotation,
    BuildStep buildStep,
  ) async {
    // Deprecated: https://docs.hive.isar.community/deprecated/hive_type_annotations
    // Avoid `@HiveType`-specific work here; static helpers below are still used
    // by `AdaptersGenerator`.
    final result = generateTypeAdapter(
      element: element,
      library: await buildStep.inputLibrary,
      typeId: readTypeId(annotation),
      adapterName: readAdapterName(annotation),
    );
    return result.content;
  }

  /// Generate a type adapter with the given information
  ///
  /// If this is an incremental update, pass the existing [schema]
  static GenerateTypeAdapterResult generateTypeAdapter({
    required Element element,
    required LibraryElement library,
    required int typeId,
    String? adapterName,
    HiveSchemaType? schema,
    Set<String> ignoredFields = const {},
    List<DartObject> converters = const [],
  }) {
    final cls = getClass(element);
    final getAccessorsResult = getAccessors(
      typeId: typeId,
      cls: cls,
      library: library,
      schema: schema,
      ignoredFields: ignoredFields,
    );

    final getters = getAccessorsResult.getters;
    final setters = getAccessorsResult.setters;
    _verifyFieldIndices(getters, setters);

    adapterName ??= generateAdapterName(cls.displayName);
    final className = '${_prefix(cls.thisType, library)}${cls.displayName}';
    final builder = cls.thisType.isEnum
        ? EnumAdapterBuilder(cls, getters, className: className)
        : ClassAdapterBuilder(cls, getters, setters, library, converters);

    final content = '''
    class $adapterName extends TypeAdapter<$className> {
      @override
      final typeId = $typeId;

      @override
      $className read(BinaryReader reader) {
        ${builder.buildRead()}
      }

      @override
      void write(BinaryWriter writer, $className obj) {
        ${builder.buildWrite()}
      }

      @override
      int get hashCode => typeId.hashCode;

      @override
      bool operator ==(Object other) =>
          identical(this, other) ||
          other is $adapterName &&
              runtimeType == other.runtimeType &&
              typeId == other.typeId;
    }
    ''';

    return GenerateTypeAdapterResult(content, getAccessorsResult.schema);
  }

  static String _prefix(InterfaceType type, LibraryElement library) {
    final element = type.element;
    final name = element.displayName;
    final fragment = library.firstFragment;
    if (fragment.scope.lookup(name).getter == element) return '';
    for (final prefix in fragment.prefixes) {
      if (prefix.scope.lookup(name).getter == element) {
        return '${prefix.name}.';
      }
    }
    return '';
  }

  static Set<String> _getAllAccessorNames(InterfaceElement cls) {
    if (cls is EnumElement) {
      return cls.constants.map((it) => it.displayName).toSet();
    }

    final constructorFields = getConstructor(cls)
        .formalParameters
        .map((it) => it.displayName)
        .toSet();

    final accessorNames = <String>{};

    final supertypes = cls.allSupertypes.map((it) => it.element);
    for (final type in [cls, ...supertypes]) {
      // Ignore Object base members
      if (const TypeChecker.typeNamed(Object, inPackage: 'core', inSdk: true)
          .isExactly(type)) {
        continue;
      }

      for (final accessor in [...type.getters, ...type.setters]) {
        // Ignore static fields on classes
        if (accessor.isStatic) continue;

        // Ignore getters without setters on classes
        if (accessor is GetterElement &&
            accessor.correspondingSetter == null &&
            !constructorFields.contains(accessor.displayName)) {
          continue;
        }

        // Ignore setters without getters on classes
        if (accessor is SetterElement && accessor.correspondingGetter == null) {
          continue;
        }

        // The display name does not have the trailing '=' for setters
        accessorNames.add(accessor.displayName);
      }
    }

    return accessorNames;
  }

  /// Collects the getters, setters, and schema for [cls]
  static GetAccessorsResult getAccessors({
    required int typeId,
    required InterfaceElement cls,
    required LibraryElement library,
    HiveSchemaType? schema,
    Set<String> ignoredFields = const {},
  }) {
    final accessorNames = _getAllAccessorNames(cls);

    final parameterDefaults = <String, String?>{};
    if (!cls.thisType.isEnum) {
      final constr = getConstructor(cls);
      for (final param in constr.formalParameters) {
        final freezedDefault = getFreezedDefault(param);
        if (freezedDefault != null) {
          parameterDefaults[param.displayName] = constantToString(
            freezedDefault,
            prefix: (t) => _prefix(t, library),
          );
        } else {
          parameterDefaults[param.displayName] = param.defaultValueCode;
        }
      }
    }

    var nextIndex = schema?.nextIndex ?? 0;
    final newSchemaFields = <String, HiveSchemaField>{};

    AdapterField? accessorToField(PropertyAccessorElement? element) {
      if (element == null) return null;

      final field = element.variable;
      final name = field.displayName;
      if (ignoredFields.contains(name)) return null;

      final annotation =
          getHiveFieldAnn(element.variable) ?? getHiveFieldAnn(element);
      if (schema == null && annotation == null) return null;

      final int index;
      if (schema != null) {
        // Only generate one id per field name
        index = schema.fields[name]?.index ??
            newSchemaFields[name]?.index ??
            nextIndex++;
      } else if (annotation != null) {
        index = annotation.index;

        // Keep track of the next index for the migration tool
        if (index >= nextIndex) nextIndex = index + 1;
      } else {
        // This should be impossible
        throw HiveError('No index found');
      }

      final fieldType = switch (element) {
        GetterElement(:final returnType) => returnType,
        SetterElement(:final formalParameters) => formalParameters.single.type,
        _ => field.type,
      };

      newSchemaFields[name] = HiveSchemaField(index: index);
      return AdapterField(
        element,
        index,
        name,
        fieldType,
        annotation?.defaultValue,
        parameterDefaults[name],
      );
    }

    final getters = <AdapterField>[];
    final setters = <AdapterField>[];
    final isEnum = cls.thisType.isEnum;
    final thisType = cls.thisType;
    for (final name in accessorNames) {
      final getter = isEnum
          ? cls.lookUpGetter(name: name, library: library)
          : thisType.lookUpGetter(name, library);
      final getterField = accessorToField(getter);
      if (getterField != null) getters.add(getterField);

      if (!isEnum) {
        final setter = thisType.lookUpSetter(name, library);
        final setterField = accessorToField(setter);
        if (setterField != null) setters.add(setterField);
      }
    }

    // Sort by index for deterministic output
    getters.sort((a, b) => a.index.compareTo(b.index));
    setters.sort((a, b) => a.index.compareTo(b.index));
    final newSchema = HiveSchemaType(
      typeId: typeId,
      nextIndex: nextIndex,
      fields: Map.fromEntries(
        newSchemaFields.entries.toList()
          ..sort((a, b) => a.value.index.compareTo(b.value.index)),
      ),
    );
    return GetAccessorsResult(getters, setters, newSchema);
  }

  static void _verifyFieldIndices(
    List<AdapterField> getters,
    List<AdapterField> setters,
  ) {
    if (getters.length > 255 || setters.length > 255) {
      throw HiveError('A HiveType cannot have more than 255 fields.');
    }

    void verifyList(List<AdapterField> fields) {
      for (final field in fields) {
        if (field.index < 0 || field.index > 255) {
          throw 'Field numbers can only be in the range 0-255.';
        }

        for (final otherField in fields) {
          if (otherField == field) continue;
          if (otherField.index == field.index) {
            throw HiveError(
              'Duplicate field number: ${field.index}. Fields "${field.name}" '
              'and "${otherField.name}" have the same number.',
            );
          }
        }
      }
    }

    verifyList(getters);
    verifyList(setters);

    final getterIndices = {for (final g in getters) g.name: g.index};
    for (final setter in setters) {
      final getterIndex = getterIndices[setter.name];
      if (getterIndex != null && getterIndex != setter.index) {
        throw HiveError(
          'Mismatched field numbers for "${setter.name}": '
          'getter has $getterIndex, setter has ${setter.index}.',
        );
      }
    }
  }
}

/// Result of [TypeAdapterGenerator.getAccessors]
@immutable
class GetAccessorsResult {
  /// The getters of the class
  final List<AdapterField> getters;

  /// The setters of the class
  final List<AdapterField> setters;

  /// The Hive schema generated for the class
  final HiveSchemaType schema;

  /// Constructor
  const GetAccessorsResult(this.getters, this.setters, this.schema);
}

/// Result of [TypeAdapterGenerator.generateTypeAdapter]
@immutable
class GenerateTypeAdapterResult {
  /// The generated content
  final String content;

  /// The generated schema
  final HiveSchemaType schema;

  /// Constructor
  const GenerateTypeAdapterResult(this.content, this.schema);
}
