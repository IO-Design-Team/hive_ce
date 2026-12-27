// Deprecated: https://docs.hive.isar.community/deprecated/hive_type_annotations
// Kept for backwards compatibility only; avoid new work here.

import 'package:meta/meta_meta.dart';
import 'package:meta/meta.dart';

/// Annotate classes with [HiveType] to generate a `TypeAdapter`.
@Target({TargetKind.type})
@immutable
class HiveType {
  /// The typeId of the annotated class.
  final int typeId;

  /// The name of the generated adapter.
  final String? adapterName;

  /// This parameter can be used to keep track of old fieldIds which must not
  /// be reused. The generator will throw an error if a legacy fieldId is
  /// used again.
  // final List<int> legacyFieldIds;

  /// If [adapterName] is not set, it'll be `"YourClass" + "Adapter"`.
  const HiveType({
    required this.typeId,
    this.adapterName,
    //this.legacyFieldIds,
  });
}
