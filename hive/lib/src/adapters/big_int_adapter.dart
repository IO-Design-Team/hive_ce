import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/frame.dart';

/// Adapter for BigInt
class BigIntAdapter extends TypeAdapter<BigInt> {
  @override
  final typeId = FrameValueType.bigInt;

  @override
  BigInt read(BinaryReader reader) {
    final len = reader.readByte();
    final intStr = reader.readString(len);
    return BigInt.parse(intStr);
  }

  @override
  void write(BinaryWriter writer, BigInt obj) {
    final intStr = obj.toString();
    if (intStr.length > 0xFF) {
      throw HiveError(
        'BigInt value is too large to serialize (${intStr.length} characters, max 255).',
      );
    }
    writer.writeByte(intStr.length);
    writer.writeString(intStr, writeByteCount: false);
  }
}
