import 'package:hive_ce_generator/src/schema_migrator.dart';
import 'package:test/test.dart';

import 'test_utils.dart';

const adapters = {
  'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 1)
class Class1 {}

@HiveType(typeId: 0)
class Class2 {
  const Class2(this.lastName, this.firstName);

  @HiveField(1)
  final String lastName;

  @HiveField(0)
  final String firstName;
}
''',
  'lib/adapters_2.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 3)
class Class3 {
  Class3({required double value}): _value = value;

  @HiveField(0)
  double _value;

  double get value => _value;
}

@HiveType(typeId: 4)
enum Enum {
  @HiveField(0)
  a,

  @HiveField(1)
  b,

  @HiveField(2)
  c,
}
''',
};

void main() {
  group('schema_migrator', () {
    test('generates schema', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          ...adapters,
        },
        output: {
          'lib/hive/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator_test/adapters.dart';
import 'package:hive_ce_generator_test/adapters_2.dart';

@GenerateAdapters([
  AdapterSpec<Class2>(),
  AdapterSpec<Class1>(),
  AdapterSpec<Class3>(),
  AdapterSpec<Enum>(),
])
part 'hive_adapters.g.dart';
''',
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 5
types:
  Class2:
    typeId: 0
    nextIndex: 2
    fields:
      firstName:
        index: 0
      lastName:
        index: 1
  Class1:
    typeId: 1
    nextIndex: 0
    fields: {}
  Class3:
    typeId: 3
    nextIndex: 1
    fields:
      value:
        index: 0
  Enum:
    typeId: 4
    nextIndex: 3
    fields:
      a:
        index: 0
      b:
        index: 1
      c:
        index: 2
''',
        },
      );
    });

    test('throws with default value', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 0)
class Class {
  @HiveField(0, defaultValue: 42)
  int? value;
}
''',
        },
        throws: SchemaMigrator.hasAnnotationDefaultValue(
          className: 'Class',
          fieldName: 'value',
        ),
      );
    });

    test('throws with no public setter', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 0)
class Class {
  @HiveField(0)
  int? _value;

  int? get value => _value;
}
''',
        },
        throws: SchemaMigrator.hasNoPublicSetter(
          className: 'Class',
          fieldName: '_value',
        ),
      );
    });

    test('throws with no public getter', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 0)
class Class {
  Class({required int value}): _value = value;

  @HiveField(0)
  int? _value;
}
''',
        },
        throws: SchemaMigrator.hasNoPublicGetter(
          className: 'Class',
          fieldName: '_value',
        ),
      );
    });

    test('adds unannotated fields to ignored fields', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 0)
class Class {
  @HiveField(0)
  int? value;

  int? value2;
}
''',
        },
        output: {
          'lib/hive/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator_test/adapters.dart';

@GenerateAdapters([
  AdapterSpec<Class>(ignoredFields: {'value2'}),
])
part 'hive_adapters.g.dart';
''',
        },
      );
    });

    test('handles empty project with no HiveType classes', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/empty.dart': '',
        },
        output: {
          'lib/hive/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';


@GenerateAdapters([])
part 'hive_adapters.g.dart';
''',
          'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 0
types: {}
''',
        },
      );
    });

    test('excludes private fields and sorts ignored fields', () async {
      await expectGeneration(
        migrate: true,
        input: {
          ...pubspec(),
          'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';

@HiveType(typeId: 0)
class Class {
  @HiveField(0)
  int? value;

  int? zebra;
  int? alpha;
  int? _secret;
}
''',
        },
        output: {
          'lib/hive/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator_test/adapters.dart';

@GenerateAdapters([
  AdapterSpec<Class>(ignoredFields: {'alpha', 'zebra'}),
])
part 'hive_adapters.g.dart';
''',
        },
      );
    });

    test(
      'works with freezed classes',
      () async {
        await expectGeneration(
          migrate: true,
          input: {
            ...pubspec(
              dependencies: {'freezed_annotation: any'},
              devDependencies: {'freezed: any'},
            ),
            'lib/adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'adapters.freezed.dart';
part 'adapters.g.dart';

@HiveType(typeId: 0)
@freezed
sealed class Class with _\$Class {
  factory Class({@HiveField(0) required int value}) = _Class;
}
''',
          },
          output: {
            'lib/hive/hive_adapters.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_generator_test/adapters.dart';

@GenerateAdapters([
  AdapterSpec<Class>(),
])
part 'hive_adapters.g.dart';
''',
            'lib/hive/hive_adapters.g.yaml': '''
$schemaComment
nextTypeId: 1
types:
  Class:
    typeId: 0
    nextIndex: 1
    fields:
      value:
        index: 0
''',
          },
        );
      },
      skip: 'Waiting on freezed analyzer 9 suport',
    );
  });
}
