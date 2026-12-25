import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/binary/frame.dart';
import 'package:meta/meta.dart';

/// Adapter for DateTime
class DateTimeAdapter<T extends DateTime> extends TypeAdapter<T> {
  @override
  final typeId = FrameValueType.dateTime;

  @override
  T read(BinaryReader reader) {
    final millis = reader.readInt();
    return DateTimeWithoutTZ.fromMillisecondsSinceEpoch(millis) as T;
  }

  @override
  void write(BinaryWriter writer, DateTime obj) {
    writer.writeInt(obj.millisecondsSinceEpoch);
  }
}

/// Legacy [DateTime] subclass without time zone metadata
@immutable
class DateTimeWithoutTZ extends DateTime {
  /// Creates a [DateTimeWithoutTZ] from [millisecondsSinceEpoch]
  DateTimeWithoutTZ.fromMillisecondsSinceEpoch(super.millisecondsSinceEpoch)
      : super.fromMillisecondsSinceEpoch();
}

/// Alternative adapter for DateTime with time zone info
class DateTimeWithTimezoneAdapter extends TypeAdapter<DateTime> {
  @override
  final typeId = FrameValueType.dateTimeWithTimezone;

  @override
  DateTime read(BinaryReader reader) {
    final value = reader.readDouble();
    final isUtc = reader.readBool();
    final millis = value.floor();
    final micros = ((value - millis) * 1000).round();
    // Not fromMicrosecondsSinceEpoch since millis * 1000 is inexact on web
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: isUtc)
        .add(Duration(microseconds: micros));
  }

  @override
  void write(BinaryWriter writer, DateTime obj) {
    final micros = obj.microsecond;
    // Older SDKs truncate millisecondsSinceEpoch instead of flooring it
    final millis =
        obj.subtract(Duration(microseconds: micros)).millisecondsSinceEpoch;
    writer.writeDouble(millis + micros / 1000);
    writer.writeBool(obj.isUtc);
  }
}
