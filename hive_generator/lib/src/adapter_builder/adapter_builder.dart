import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:meta/meta.dart';

/// Metadata about a field in a class adapter
@immutable
class AdapterField {
  /// The corresponding element for this field
  final PropertyAccessorElement element;

  /// The index of the field
  ///
  /// Determines the order fields are read and written
  final int index;

  /// The name of the field
  final String name;

  /// The type of the field
  final DartType type;

  /// A default value provided by the field annotation
  final DartObject? annotationDefault;

  /// A default value provided by the constructor
  final String? constructorDefault;

  /// Constructor
  const AdapterField(
    this.element,
    this.index,
    this.name,
    this.type,
    this.annotationDefault,
    this.constructorDefault,
  );
}

/// Base builder for generating `read` and `write` bodies of a `TypeAdapter`
@immutable
abstract class AdapterBuilder {
  /// The class or enum being adapted
  final InterfaceElement cls;

  /// Fields written by the generated adapter
  final List<AdapterField> getters;

  /// Mutable fields assigned by the generated adapter
  final List<AdapterField> setters;

  /// Creates an [AdapterBuilder] for [cls]
  const AdapterBuilder(
    this.cls,
    this.getters, [
    this.setters = const <AdapterField>[],
  ]);

  /// Builds the body of the adapter's `read` method
  String buildRead();

  /// Builds the body of the adapter's `write` method
  String buildWrite();
}
