import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:storage_benchmark/test_model.dart';

part 'database.g.dart';

class _UtcDateTimeConverter extends TypeConverter<DateTime, int> {
  const _UtcDateTimeConverter();

  @override
  DateTime fromSql(int fromDb) =>
      DateTime.fromMicrosecondsSinceEpoch(fromDb, isUtc: true);

  @override
  int toSql(DateTime value) => value.microsecondsSinceEpoch;
}

class _StringListConverter extends TypeConverter<List<String>, String> {
  const _StringListConverter();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

class _StringMapConverter extends TypeConverter<Map<String, String>, String> {
  const _StringMapConverter();

  @override
  Map<String, String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as Map).cast<String, String>();

  @override
  String toSql(Map<String, String> value) => jsonEncode(value);
}

@UseRowClass(TestModel, generateInsertable: true)
class TestModels extends Table {
  TextColumn get id => text()();
  IntColumn get sequence => integer()();
  TextColumn get name => text()();
  TextColumn get email => text()();
  TextColumn get bio => text()();
  RealColumn get score => real()();
  BoolColumn get active => boolean()();
  IntColumn get createdAt => integer().map(const _UtcDateTimeConverter())();
  TextColumn get tags => text().map(const _StringListConverter())();
  TextColumn get metadata => text().map(const _StringMapConverter())();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [TestModels])
class TestDatabase extends _$TestDatabase {
  TestDatabase(super.e);

  @override
  int get schemaVersion => 1;
}
