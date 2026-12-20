import 'package:built_collection/built_collection.dart';
import 'package:example/hive/collection_converters.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:meta/meta.dart';

@GenerateAdapters(
  [
    AdapterSpec<ClassSpec1>(),
    AdapterSpec<ClassSpec2>(),
    AdapterSpec<ClassSpec3>(),
    AdapterSpec<ClassSpec4>(),
    AdapterSpec<EnumSpec>(),
  ],
  firstTypeId: 50,
  converters: [
    UriConverter(),
    IListConverter(),
    ISetConverter(),
    IMapConverter(),
    BuiltListConverter(),
    BuiltSetConverter(),
    BuiltMapConverter(),
  ],
)
part 'hive_adapters.g.dart';

class UriConverter implements HiveConverter<Uri, String> {
  const UriConverter();

  @override
  Uri fromHive(String value) => Uri.parse(value);

  @override
  String toHive(Uri value) => value.toString();
}

@immutable
class ClassSpec1 {
  final int value;
  final int value2;

  const ClassSpec1(this.value, this.value2);
}

@immutable
class ClassSpec2 {
  final String value;
  final String value2;
  final Iterable<String> iterable;
  final Set<String> set;
  final List<String> list;

  // One IListConverter handles both element types without extra type IDs.
  final IList<String> names;
  final IList<int> numbers;
  final ISet<String> iSet;
  final IMap<String, String> iMap;

  final BuiltList<String> builtList;
  final BuiltSet<String> builtSet;
  final BuiltMap<String, String> builtMap;
  final BuiltMap<String, BuiltMap<String, String>> nestedMap;

  const ClassSpec2(
    this.value,
    this.value2,
    this.iterable,
    this.set,
    this.list, {
    required this.names,
    required this.numbers,
    required this.iSet,
    required this.iMap,
    required this.builtList,
    required this.builtSet,
    required this.builtMap,
    required this.nestedMap,
  });
}

class ClassSpec3 {
  int? value;
  Uri? uri;
}

class ClassSpec4<T extends Object> {}

enum EnumSpec {
  value1,
  value2;

  EnumSpec get getter => EnumSpec.value2;
}
