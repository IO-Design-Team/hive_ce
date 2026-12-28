// GENERATED CODE - DO NOT MODIFY BY HAND

// ignore_for_file: unnecessary_const, require_trailing_commas, document_ignores

part of 'hive_adapters.dart';

// **************************************************************************
// AdaptersGenerator
// **************************************************************************

class ClassSpec1Adapter extends TypeAdapter<ClassSpec1> {
  @override
  final typeId = 50;

  @override
  ClassSpec1 read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0, field1;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        default:
          reader.read();
      }
    }
    return ClassSpec1((field0 as num).toInt(), (field1 as num).toInt());
  }

  @override
  void write(BinaryWriter writer, ClassSpec1 obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.value)
      ..writeByte(1)
      ..write(obj.value2);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassSpec1Adapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ClassSpec2Adapter extends TypeAdapter<ClassSpec2> {
  @override
  final typeId = 51;

  @override
  ClassSpec2 read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0,
        field1,
        field2,
        field3,
        field4,
        field5,
        field6,
        field7,
        field8,
        field9,
        field10,
        field11,
        field12;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        case 2:
          field2 = reader.read();
        case 3:
          field3 = reader.read();
        case 4:
          field4 = reader.read();
        case 5:
          field5 = reader.read();
        case 6:
          field6 = reader.read();
        case 7:
          field7 = reader.read();
        case 8:
          field8 = reader.read();
        case 9:
          field9 = reader.read();
        case 10:
          field10 = reader.read();
        case 11:
          field11 = reader.read();
        case 12:
          field12 = reader.read();
        default:
          reader.read();
      }
    }
    return ClassSpec2(
      field0 as String,
      field1 as String,
      (field2 as List).cast<String>(),
      (field3 as Set).cast<String>(),
      (field4 as List).cast<String>(),
      names: const IListConverter<String>().fromHive(
        (field5 as List).cast<String>(),
      ),
      numbers: const IListConverter<int>().fromHive(
        (field6 as List).cast<int>(),
      ),
      iSet: const ISetConverter<String>().fromHive(
        (field7 as Set).cast<String>(),
      ),
      iMap: const IMapConverter<String, String>().fromHive(
        (field8 as Map).cast<String, String>(),
      ),
      builtList: const BuiltListConverter<String>().fromHive(
        (field9 as List).cast<String>(),
      ),
      builtSet: const BuiltSetConverter<String>().fromHive(
        (field10 as Set).cast<String>(),
      ),
      builtMap: const BuiltMapConverter<String, String>().fromHive(
        (field11 as Map).cast<String, String>(),
      ),
      nestedMap: const BuiltMapConverter<String, BuiltMap<String, String>>()
          .fromHive(
            (field12 as Map).map(
              (k, v) => MapEntry(
                k as String,
                const BuiltMapConverter<String, String>().fromHive(
                  (v as Map).cast<String, String>(),
                ),
              ),
            ),
          ),
    );
  }

  @override
  void write(BinaryWriter writer, ClassSpec2 obj) {
    writer
      ..writeByte(13)
      ..writeByte(0)
      ..write(obj.value)
      ..writeByte(1)
      ..write(obj.value2)
      ..writeByte(2)
      ..write(obj.iterable.toList())
      ..writeByte(3)
      ..write(obj.set)
      ..writeByte(4)
      ..write(obj.list)
      ..writeByte(5)
      ..write(const IListConverter<String>().toHive(obj.names))
      ..writeByte(6)
      ..write(const IListConverter<int>().toHive(obj.numbers))
      ..writeByte(7)
      ..write(const ISetConverter<String>().toHive(obj.iSet))
      ..writeByte(8)
      ..write(const IMapConverter<String, String>().toHive(obj.iMap))
      ..writeByte(9)
      ..write(const BuiltListConverter<String>().toHive(obj.builtList))
      ..writeByte(10)
      ..write(const BuiltSetConverter<String>().toHive(obj.builtSet))
      ..writeByte(11)
      ..write(const BuiltMapConverter<String, String>().toHive(obj.builtMap))
      ..writeByte(12)
      ..write(
        const BuiltMapConverter<String, BuiltMap<String, String>>()
            .toHive(obj.nestedMap)
            .map(
              (k, v) => MapEntry(
                k,
                const BuiltMapConverter<String, String>().toHive(v),
              ),
            ),
      );
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassSpec2Adapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class EnumSpecAdapter extends TypeAdapter<EnumSpec> {
  @override
  final typeId = 52;

  @override
  EnumSpec read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return EnumSpec.value1;
      case 1:
        return EnumSpec.value2;
      default:
        return EnumSpec.value1;
    }
  }

  @override
  void write(BinaryWriter writer, EnumSpec obj) {
    switch (obj) {
      case EnumSpec.value1:
        writer.writeByte(0);
      case EnumSpec.value2:
        writer.writeByte(1);
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EnumSpecAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ClassSpec3Adapter extends TypeAdapter<ClassSpec3> {
  @override
  final typeId = 53;

  @override
  ClassSpec3 read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    dynamic field0, field1;
    for (var i = 0; i < numOfFields; i++) {
      switch (reader.readByte()) {
        case 0:
          field0 = reader.read();
        case 1:
          field1 = reader.read();
        default:
          reader.read();
      }
    }
    return ClassSpec3()
      ..value = (field0 as num?)?.toInt()
      ..uri = switch (field1) {
        null => null,
        final v => const UriConverter().fromHive(v as String),
      };
  }

  @override
  void write(BinaryWriter writer, ClassSpec3 obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.value)
      ..writeByte(1)
      ..write(switch (obj.uri) {
        null => null,
        final v => const UriConverter().toHive(v),
      });
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassSpec3Adapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ClassSpec4Adapter extends TypeAdapter<ClassSpec4> {
  @override
  final typeId = 54;

  @override
  ClassSpec4 read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    for (var i = 0; i < numOfFields; i++) {
      reader
        ..readByte()
        ..read();
    }
    return ClassSpec4();
  }

  @override
  void write(BinaryWriter writer, ClassSpec4 obj) {
    writer.writeByte(0);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassSpec4Adapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
