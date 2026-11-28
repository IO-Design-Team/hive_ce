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
    dynamic field0;
    dynamic field1;
    dynamic field2;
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
  });
}
