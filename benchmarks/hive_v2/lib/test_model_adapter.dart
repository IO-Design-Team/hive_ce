import 'package:hive/hive.dart';
import 'package:storage_benchmark/test_model.dart';

class TestModelAdapter extends TypeAdapter<TestModel> {
  @override
  final typeId = 0;

  @override
  TestModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return TestModel(
      id: fields[0] as String,
      sequence: (fields[1] as num).toInt(),
      name: fields[2] as String,
      email: fields[3] as String,
      bio: fields[4] as String,
      score: (fields[5] as num).toDouble(),
      active: fields[6] as bool,
      createdAt: fields[7] as DateTime,
      tags: (fields[8] as List).cast<String>(),
      metadata: (fields[9] as Map).cast<String, String>(),
    );
  }

  @override
  void write(BinaryWriter writer, TestModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.sequence)
      ..writeByte(2)
      ..write(obj.name)
      ..writeByte(3)
      ..write(obj.email)
      ..writeByte(4)
      ..write(obj.bio)
      ..writeByte(5)
      ..write(obj.score)
      ..writeByte(6)
      ..write(obj.active)
      ..writeByte(7)
      ..write(obj.createdAt)
      ..writeByte(8)
      ..write(obj.tags)
      ..writeByte(9)
      ..write(obj.metadata);
  }
}
