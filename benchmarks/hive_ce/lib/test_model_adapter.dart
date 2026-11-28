import 'package:hive_ce/hive_ce.dart';
import 'package:storage_benchmark/test_model.dart';

class TestModelAdapter extends TypeAdapter<TestModel> {
  @override
  final typeId = 0;

  @override
  TestModel read(BinaryReader reader) {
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
        field9;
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
        default:
          reader.read();
      }
    }
    return TestModel(
      testModelFieldZero: (field0 as num).toInt(),
      testModelFieldOne: (field1 as num).toInt(),
      testModelFieldTwo: (field2 as num).toInt(),
      testModelFieldThree: (field3 as num).toInt(),
      testModelFieldFour: (field4 as num).toInt(),
      testModelFieldFive: (field5 as num).toInt(),
      testModelFieldSix: (field6 as num).toInt(),
      testModelFieldSeven: (field7 as num).toInt(),
      testModelFieldEight: (field8 as num).toInt(),
      testModelFieldNine: (field9 as num).toInt(),
    );
  }

  @override
  void write(BinaryWriter writer, TestModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.testModelFieldZero)
      ..writeByte(1)
      ..write(obj.testModelFieldOne)
      ..writeByte(2)
      ..write(obj.testModelFieldTwo)
      ..writeByte(3)
      ..write(obj.testModelFieldThree)
      ..writeByte(4)
      ..write(obj.testModelFieldFour)
      ..writeByte(5)
      ..write(obj.testModelFieldFive)
      ..writeByte(6)
      ..write(obj.testModelFieldSix)
      ..writeByte(7)
      ..write(obj.testModelFieldSeven)
      ..writeByte(8)
      ..write(obj.testModelFieldEight)
      ..writeByte(9)
      ..write(obj.testModelFieldNine);
  }
}
