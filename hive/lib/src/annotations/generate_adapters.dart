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

  /// Field converters shared by all [specs], including nested collection
  /// elements and map keys. Only one converter may match each type.
  /// Nulls pass through unchanged for non-nullable converters.
  final List<HiveConverter> converters;
}

/// Converts [T] to a Hive-storable [S] without a separate type ID.
///
/// Register a const instance in [GenerateAdapters.converters]. For generic
/// collections, declare type parameters in the collection's order and omit
/// them at registration. The generator supplies each field's type arguments.
///
/// ```dart
/// @GenerateAdapters([AdapterSpec<Bookmark>()], converters: [UriConverter()])
/// part 'hive_adapters.g.dart';
/// ```
abstract interface class HiveConverter<T, S extends Object> {
  /// Restores the field from its stored representation.
  T fromHive(S value);

  /// Returns the representation to store in Hive.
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
