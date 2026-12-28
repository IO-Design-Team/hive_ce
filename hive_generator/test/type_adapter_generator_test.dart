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

    test('handles lazy Iterable fields and custom Iterable subclasses',
        () async {
      await expectGeneration(
        input: {
          ...pubspec(),
          'lib/iterables.dart': '''
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
import 'package:hive_ce/src/binary/binary_writer_impl.dart';

part 'iterables.g.dart';

class IterableHolder {
  IterableHolder(this.required, this.optional);

  final Iterable<int> required;
  final Iterable<int>? optional;
}

class CustomIterable extends Iterable<int> {
  CustomIterable(this.items);

  final List<int> items;

  @override
  Iterator<int> get iterator => items.iterator;
}

class CustomIterableHolder {
  CustomIterableHolder(this.custom);

  final CustomIterable custom;
}

@GenerateAdapters([
  AdapterSpec<IterableHolder>(),
  AdapterSpec<CustomIterable>(),
  AdapterSpec<CustomIterableHolder>(),
])
T roundTrip<T>(TypeAdapter<T> adapter, T value) {
  final writer = BinaryWriterImpl(Hive);
  adapter.write(writer, value);
  return adapter.read(BinaryReaderImpl(writer.toBytes(), Hive));
}

void main() {
  final iterAdapter = IterableHolderAdapter();
  final iter = roundTrip(
    iterAdapter,
    IterableHolder(
      [1, 2, 3].where((x) => x.isOdd),
      [4, 5, 6].where((x) => x.isEven),
    ),
  );
  assert(iter.required.toList().join(',') == '1,3');
  assert(iter.optional?.toList().join(',') == '4,6');

  final nullIter = roundTrip(
    iterAdapter,
    IterableHolder([1].where((x) => x > 0), null),
  );
  assert(nullIter.required.single == 1 && nullIter.optional == null);

  Hive
    ..registerAdapter(CustomIterableAdapter())
    ..registerAdapter(CustomIterableHolderAdapter());
  final custom = roundTrip(
    CustomIterableHolderAdapter(),
    CustomIterableHolder(CustomIterable([1, 2, 3])),
  );
  assert(custom.custom.items.join(',') == '1,2,3');
}
''',
        },
        run: 'lib/iterables.dart',
      );
    });
  });
}
