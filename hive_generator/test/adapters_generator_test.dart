import 'package:test/test.dart';

import 'test_utils.dart';

const directives = '''
import 'package:hive_ce/hive_ce.dart';
part 'hive_adapters.g.dart';''';

const personSchema = '''
$schemaComment
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
''';

void main() {
  group('adapters_generator', () {
    test('fresh', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person>()])
class Person {
  const Person({required this.name, required this.age});

  final String name;
  final int age;
}
''',
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': personSchema,
        },
      );
    });

    test('nested collection casts do not shadow import prefixes', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/enums.dart': 'enum Kind { a, b } enum Status { active }',
          'lib/catalog.dart': '''
import 'enums.dart';
export 'enums.dart' show Kind;

class Catalog {
  List<List<Kind>>? categories;
  List<List<Status>>? statuses;
}
''',
          'lib/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'enums.dart' as e;
import 'catalog.dart';

@GenerateAdapters([AdapterSpec<Catalog>()])
part 'hive_adapters.g.dart';

void main() {
  Catalog()
    ..categories = [[e.Kind.a]]
    ..statuses = [[e.Status.active]];
}
''',
        },
        run: 'lib/hive_adapters.dart',
      );
    });

    test('converters distinguish missing fields from stored nulls', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/converters.dart': '''
import 'package:hive_ce/hive_ce.dart';

enum Unit { seconds }

class TimeConverter implements HiveConverter<Duration, int?> {
  const TimeConverter(this.unit);
  final Unit unit;
  Duration fromHive(int? n) => Duration(seconds: n ?? 0);
  int? toHive(Duration d) => d == Duration.zero ? null : d.inSeconds;
}

class Uris implements HiveConverter<Uri?, String> {
  static const instance = Uris._();
  const Uris._();
  Uri? fromHive(String s) => s.isEmpty ? null : Uri.parse(s);
  String toHive(Uri? uri) => uri?.toString() ?? '';
}
''',
          'lib/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'converters.dart' as c;

@GenerateAdapters(
  [AdapterSpec<Item>()],
  converters: [c.TimeConverter(c.Unit.seconds), c.Uris.instance],
)
part 'hive_adapters.g.dart';

class Item {
  Item({this.delay = const Duration(seconds: 99)});
  final Duration delay;
  Uri? homepage;
}

void main() {
  final adapter = ItemAdapter();
  final empty = BinaryWriterImpl(Hive)..writeByte(0);
  final old = adapter.read(BinaryReaderImpl(empty.toBytes(), Hive));
  assert(old.delay.inSeconds == 99 && old.homepage == null);

  final writer = BinaryWriterImpl(Hive);
  adapter.write(writer, Item(delay: Duration.zero));
  final stored = BinaryReaderImpl(writer.toBytes(), Hive);
  assert(stored.readByte() == 2 && stored.readByte() == 0);
  assert(stored.read() == null && stored.readByte() == 1 && stored.read() == '');
  final copy = adapter.read(BinaryReaderImpl(writer.toBytes(), Hive));
  assert(copy.delay == Duration.zero && copy.homepage == null);
}
''',
        },
        run: 'lib/hive_adapters.dart',
      );
    });

    test('round trips converted fields and nested collections', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/converters.dart': '''
import 'package:hive_ce/hive_ce.dart';

class Items<T extends Object> {
  const Items(this.values);
  final List<T> values;
}

class ItemsConverter<T extends Object> implements HiveConverter<Items<T>, List<T>> {
  const ItemsConverter();
  Items<T> fromHive(List<T> value) => Items(value);
  List<T> toHive(Items<T> value) => value.values;
}

class DurationConverter implements HiveConverter<Duration, int> {
  const DurationConverter.offset(this.offset);
  final int offset;
  Duration fromHive(int value) => Duration(seconds: value - offset);
  int toHive(Duration value) => value.inSeconds + offset;
}
''',
          'lib/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
import 'converters.dart' as c;

@GenerateAdapters(
  [AdapterSpec<Example>()],
  converters: [c.ItemsConverter(), c.DurationConverter.offset(10)],
)
part 'hive_adapters.g.dart';

class Example {
  Example({this.delay = Duration.zero});
  final Duration delay;
  c.Items<c.Items<String>>? names;
  Map<Duration, Set<Duration?>>? times;
  Map<Duration, String>? labels;
  Map<String, c.Items<int>?>? counts;
}

void main() {
  const delay = Duration(seconds: 2);
  final obj = Example(delay: delay)
    ..names = const c.Items([c.Items(['a'])])
    ..times = {delay: {delay, null}}
    ..labels = {delay: 'short'}
    ..counts = {'some': const c.Items([42]), 'none': null};

  final adapter = ExampleAdapter();
  final writer = BinaryWriterImpl(Hive);
  adapter.write(writer, obj);
  final bytes = writer.toBytes();
  final reader = BinaryReaderImpl(bytes, Hive);
  final fields = {
    for (var i = reader.readByte(); i > 0; i--) reader.readByte(): reader.read(),
  };
  // Duration also round trips through Hive's built-in adapter.
  assert(fields[0] == 12);
  assert(fields[2][12].contains(12));
  assert(fields[3][12] == 'short');

  final copy = adapter.read(BinaryReaderImpl(bytes, Hive));
  assert(copy.delay == delay);
  assert(copy.names!.values.single.values.single == 'a');
  assert(copy.times![delay]!.contains(delay));
  assert(copy.times![delay]!.contains(null));
  assert(copy.labels![delay] == 'short');
  assert(copy.counts!['some']!.values.single == 42);
  assert(copy.counts!.containsKey('none') && copy.counts!['none'] == null);

  final empty = BinaryWriterImpl(Hive)..writeByte(0);
  final old = adapter.read(BinaryReaderImpl(empty.toBytes(), Hive));
  assert(old.delay == Duration.zero && old.names == null);
}
''',
        },
        run: 'lib/hive_adapters.dart',
      );
    });

    for (final (fields, converters, error) in [
      (
        'int value = 0;',
        'Converter<int, List<String>>(), Converter<String, Map<bool, int>>()',
        'Cyclic Hive converter dependency: int -> String -> int.'
      ),
      (
        'int value = 0;',
        'Converter<int, String>(), Converter<int, double>()',
        'Multiple Hive converters match int.'
      ),
      (
        'List<int?> values = [];',
        'Converter<int, String?>()',
        'Cannot distinguish null from a converted int'
      ),
      (
        'final Uri url; Item(String url) : url = Uri.parse(url);',
        'Converter<Uri, String>()',
        'Cannot pass converted field url of type Uri to a String parameter'
      ),
    ]) {
      test(error, () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/hive_adapters.dart': '''
$directives

class Converter<T, S> implements HiveConverter<T, S> {
  const Converter();
  T fromHive(S value) => throw UnimplementedError();
  S toHive(T value) => throw UnimplementedError();
}

@GenerateAdapters([AdapterSpec<Item>()], converters: [$converters])
class Item {
  $fields
}
''',
          },
          throws: error,
        );
      });
    }

    test('add type', () async {
      // Adding Person2 should result in Person2 having a typeId of 1 no matter
      // the order in the annotation
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person2>(), AdapterSpec<Person>()])
class Person {
  const Person({required this.name, required this.age});

  final String name;
  final int age;
}

class Person2 {
  const Person2({required this.name, required this.age});

  final String name;
  final int age;
}
''',
          'lib/hive/hive_adapters.g.yaml': personSchema,
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 2
types:
  Person:
    typeId: 0
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
  Person2:
    typeId: 1
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
''',
        },
      );
    });

    test('add and remove type', () async {
      // Adding Person2 while removing Person should result in Person2 having a
      // typeId of 1
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person2>()])
class Person2 {
  const Person2({required this.name, required this.age});

  final String name;
  final int age;
}
''',
          'lib/hive/hive_adapters.g.yaml': personSchema,
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 2
types:
  Person2:
    typeId: 1
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
''',
        },
      );
    });

    test('add field', () async {
      // A new field on Person should have the last index no matter the order
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person>()])
class Person {
  const Person({required this.balance, required this.name, required this.age});

  final double balance;
  final String name;
  final int age;
}
''',
          'lib/hive/hive_adapters.g.yaml': personSchema,
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 3
    fields:
      name:
        index: 0
      age:
        index: 1
      balance:
        index: 2
''',
        },
      );
    });

    test('ignored fields', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
  $directives
  
  @GenerateAdapters([AdapterSpec<Person>(ignoredFields: {'balance', 'age'})])
  class Person {
    const Person({required this.balance, required this.name, required this.age, required this.credit});
  
    final double balance;
    final String name;
    final int age;
    final int credit;
  }
  ''',
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 2
    fields:
      name:
        index: 0
      credit:
        index: 1
''',
        },
      );
    });

    test('add and remove field', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person>()])
class Person {
  const Person({required this.name, required this.balance});

  final String name;
  final double balance;
}
''',
          'lib/hive/hive_adapters.g.yaml': personSchema,
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 3
    fields:
      name:
        index: 0
      balance:
        index: 2
''',
        },
      );
    });

    group('validates schema', () {
      test('with invalid next type ID', () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([])
void _() {}
''',
            'lib/hive/hive_adapters.g.yaml': '''
nextTypeId: 0
types:
  Person:
    typeId: 0
    nextIndex: 0
    fields: {}
''',
          },
          throws: 'Invalid schema: Next type ID is invalid',
        );
      });

      test('with invalid next field index', () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([])
void _() {}
''',
            'lib/hive/hive_adapters.g.yaml': '''
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 0
    fields:
      name:
        index: 0
''',
          },
          throws: 'Invalid schema: Next index is invalid for type ID 0',
        );
      });

      test('with duplicate type ID', () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([])
void _() {}
''',
            'lib/hive/hive_adapters.g.yaml': '''
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 0
    fields: {}
  Person2:
    typeId: 0
    nextIndex: 0
    fields: {}
''',
          },
          throws: 'Invalid schema: Duplicate type ID 0',
        );
      });

      test('with duplicate field index', () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([])
void _() {}
''',
            'lib/hive/hive_adapters.g.yaml': '''
nextTypeId: 1
types:
  Person:
    typeId: 0
    nextIndex: 0
    fields:
      name:
        index: 0
      age:
        index: 0
''',
          },
          throws: 'Invalid schema: Duplicate field index 0 for type ID 0',
        );
      });
    });

    test('reserved type ids', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/hive/hive_adapters.dart': '''
$directives

@GenerateAdapters([AdapterSpec<Person>(), AdapterSpec<Person2>()], reservedTypeIds: {1})
class Person {
  const Person({required this.name, required this.age});

  final String name;
  final int age;
}

class Person2 {
  const Person2({required this.name, required this.age});

  final String name;
  final int age;
}
''',
        },
        output: {
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 3
types:
  Person:
    typeId: 0
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
  Person2:
    typeId: 2
    nextIndex: 2
    fields:
      name:
        index: 0
      age:
        index: 1
''',
        },
      );
    });
  });
}
