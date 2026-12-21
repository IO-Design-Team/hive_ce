import 'package:meta/meta.dart';

/// Annotation to generate TypeAdapters for the given [specs]
@immutable
class GenerateAdapters {
  /// Constructor
  // coverage:ignore-start
  const GenerateAdapters(
    this.specs, {
    this.firstTypeId = 0,
    this.reservedTypeIds = const {},
    this.converters = const [],
  });
  // coverage:ignore-end

  /// The classes to generate TypeAdapters for
  final List<AdapterSpec> specs;

  /// The first typeId to use
  final int firstTypeId;

  /// Reserved type ids
  ///
  /// These type ids will be skipped during generation
  final Set<int> reservedTypeIds;

  /// Converters used when generating adapters for [specs]
  final List<HiveConverter> converters;
}

/// Converts [T] to and from a type [S] that Hive can store
///
/// Pass a const instance to [GenerateAdapters.converters]. For generic types
/// like collections, omit the type arguments when registering and the generator
/// will infer them for each field.
abstract interface class HiveConverter<T extends Object, S extends Object> {
  /// Convert a stored value back to [T]
  T fromHive(S value);

  /// Convert [value] to a value Hive can store
  S toHive(T value);
}

/// Configuration that specifies the generation of a TypeAdapter
@immutable
class AdapterSpec<T> {
  /// Constructor
  // coverage:ignore-start
  const AdapterSpec({this.ignoredFields = const {}});
  // coverage:ignore-end

  /// Fields that should be ignored
  ///
  /// This should only be used to simplify migrations from `HiveType`
  /// annotations. Model classes should only contain fields to be persisted.
  final Set<String> ignoredFields;
}
