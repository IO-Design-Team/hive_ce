import 'package:hive_ce_generator/src/helper/helper.dart';
import 'package:test/test.dart';

import 'test_utils.dart';

void main() {
  group('generateName', () {
    test('.generateName()', () {
      expect(generateAdapterName(r'_$User'), 'UserAdapter');
      expect(
        generateAdapterName(r'_$_SomeClass'),
        'SomeClassAdapter',
      );
    });
  });

  group('TypeAdapterGenerator', () {
    test('generates switch-based read and drains empty adapters', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/item.dart': '''
import 'package:hive_ce/hive_ce.dart';

part 'item.g.dart';

@HiveType(typeId: 0)
class Empty {}

@HiveType(typeId: 1)
class Item {
  Item(this.a, {this.b = 'x'});

  @HiveField(0)
  final int a;

  @HiveField(1)
  final String b;

  @HiveField(2)
  int? c;
}
''',
        },
        output: {
          'lib/item.g.dart': '''
// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'item.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class EmptyAdapter extends TypeAdapter<Empty> {
  @override
  final typeId = 0;

  @override
  Empty read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    for (var i = 0; i < numOfFields; i++) {
      reader
        ..readByte()
        ..read();
    }
    return Empty();
  }

  @override
  void write(BinaryWriter writer, Empty obj) {
    writer.writeByte(0);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmptyAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ItemAdapter extends TypeAdapter<Item> {
  @override
  final typeId = 1;

  @override
  Item read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0, field1, field2;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        case 2:
          field2 = reader.read();
        default:
          reader.read();
      }
    }
    return Item(
      (field0 as num).toInt(),
      b: field1 == null ? 'x' : field1 as String,
    )..c = (field2 as num?)?.toInt();
  }

  @override
  void write(BinaryWriter writer, Item obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.a)
      ..writeByte(1)
      ..write(obj.b)
      ..writeByte(2)
      ..write(obj.c);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ItemAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
''',
        },
      );
    });

    test('handles enhanced enums and ignored enum constants', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/status.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';

part 'status.g.dart';

@GenerateAdapters([AdapterSpec<Status>(ignoredFields: {'legacy'})])
enum Status {
  active._(1),
  legacy._(2);

  const Status._(this.code);
  final int code;

  static Status get fallback => active;
}

void main() {
  final adapter = StatusAdapter();
  final writer = BinaryWriterImpl(Hive);
  adapter.write(writer, Status.active);
  assert(
    adapter.read(BinaryReaderImpl(writer.toBytes(), Hive)) == Status.active,
  );

  var threw = false;
  try {
    adapter.write(BinaryWriterImpl(Hive), Status.legacy);
  } on HiveError {
    threw = true;
  }
  assert(threw);
}
''',
        },
        run: 'lib/status.dart',
      );
    });

    test(
      'resolves generic superclass accessors and ignores write-only setters',
      () async {
        await expectGeneration(
          input: {
            ...pubspec(),
            'lib/models.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';

part 'models.g.dart';

class Base<T> {
  Base(this.value);

  final T value;
}

class Child extends Base<String> {
  Child(super.value);
}

class WriteOnly {
  int a = 0;

  set secret(int value) {}
}

@GenerateAdapters([AdapterSpec<Child>(), AdapterSpec<WriteOnly>()])
void main() {
  final childAdapter = ChildAdapter();
  final childWriter = BinaryWriterImpl(Hive);
  childAdapter.write(childWriter, Child('hi'));
  assert(
    childAdapter.read(BinaryReaderImpl(childWriter.toBytes(), Hive)).value ==
        'hi',
  );

  final writeOnlyAdapter = WriteOnlyAdapter();
  final writeOnlyWriter = BinaryWriterImpl(Hive);
  writeOnlyAdapter.write(writeOnlyWriter, WriteOnly()..a = 7);
  final bytes = writeOnlyWriter.toBytes();
  assert(BinaryReaderImpl(bytes, Hive).readByte() == 1);
  assert(writeOnlyAdapter.read(BinaryReaderImpl(bytes, Hive)).a == 7);
}
''',
          },
          run: 'lib/models.dart',
        );
      },
    );

    test('throws when a type has more than 255 fields', () async {
      final fields = List.generate(256, (i) => 'int f$i = 0;').join('\n  ');
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/too_many.dart': '''
import 'package:hive_ce/hive_ce.dart';

part 'too_many.g.dart';

@GenerateAdapters([AdapterSpec<TooMany>()])
class TooMany {
  $fields
}
''',
        },
        throws: 'A HiveType cannot have more than 255 fields.',
      );
    });

    test('throws on mismatched getter and setter field indices', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/mismatched.dart': '''
import 'package:hive_ce/hive_ce.dart';

part 'mismatched.g.dart';

@HiveType(typeId: 0)
class Mismatched {
  @HiveField(0)
  int get x => 0;

  @HiveField(1)
  set x(int value) {}
}
''',
        },
        throws: 'Mismatched field numbers for "x": getter has 0, setter has 1.',
      );
    });

    test('handles empty set default values', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/set_default.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';

part 'set_default.g.dart';

@HiveType(typeId: 0)
class SetDefault {
  @HiveField(0, defaultValue: <int>{})
  Set<int> tags = const {};
}

void main() {
  final empty = BinaryWriterImpl(Hive)..writeByte(0);
  final setDefault =
      SetDefaultAdapter().read(BinaryReaderImpl(empty.toBytes(), Hive));
  assert(setDefault.tags.isEmpty);
}
''',
        },
        run: 'lib/set_default.dart',
      );
    });

    test('preserves skipped optional positional constructor defaults',
        () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/skipped_positional.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';

part 'skipped_positional.g.dart';

@GenerateAdapters([
  AdapterSpec<SkippedPositional>(ignoredFields: {'ignored'}),
])
class SkippedPositional {
  SkippedPositional([this.ignored = 'default', this.kept = 0]);

  final String ignored;
  final int kept;
}

void main() {
  final adapter = SkippedPositionalAdapter();
  final writer = BinaryWriterImpl(Hive);
  adapter.write(writer, SkippedPositional('custom', 42));
  final copy = adapter.read(BinaryReaderImpl(writer.toBytes(), Hive));
  assert(copy.ignored == 'default' && copy.kept == 42);
}
''',
        },
        run: 'lib/skipped_positional.dart',
      );
    });

    test('formats record types with import prefixes', () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/item.dart': 'class Item {}',
          'lib/record_holder.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'item.dart' as prefix;

part 'record_holder.g.dart';

@GenerateAdapters([AdapterSpec<RecordHolder>()])
class RecordHolder {
  RecordHolder(this.single, this.named);

  final (prefix.Item,) single;
  final (int, {prefix.Item item})? named;
}

void main() {
  RecordHolderAdapter();
}
''',
        },
        run: 'lib/record_holder.dart',
      );
    });
  });
}
