// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $TestModelsTable extends TestModels
    with TableInfo<$TestModelsTable, TestModel> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TestModelsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emailMeta = const VerificationMeta('email');
  @override
  late final GeneratedColumn<String> email = GeneratedColumn<String>(
    'email',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bioMeta = const VerificationMeta('bio');
  @override
  late final GeneratedColumn<String> bio = GeneratedColumn<String>(
    'bio',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scoreMeta = const VerificationMeta('score');
  @override
  late final GeneratedColumn<double> score = GeneratedColumn<double>(
    'score',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($TestModelsTable.$convertercreatedAt);
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> tags =
      GeneratedColumn<String>(
        'tags',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($TestModelsTable.$convertertags);
  @override
  late final GeneratedColumnWithTypeConverter<Map<String, String>, String>
  metadata = GeneratedColumn<String>(
    'metadata',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  ).withConverter<Map<String, String>>($TestModelsTable.$convertermetadata);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sequence,
    name,
    email,
    bio,
    score,
    active,
    createdAt,
    tags,
    metadata,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'test_models';
  @override
  VerificationContext validateIntegrity(
    Insertable<TestModel> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sequenceMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('email')) {
      context.handle(
        _emailMeta,
        email.isAcceptableOrUnknown(data['email']!, _emailMeta),
      );
    } else if (isInserting) {
      context.missing(_emailMeta);
    }
    if (data.containsKey('bio')) {
      context.handle(
        _bioMeta,
        bio.isAcceptableOrUnknown(data['bio']!, _bioMeta),
      );
    } else if (isInserting) {
      context.missing(_bioMeta);
    }
    if (data.containsKey('score')) {
      context.handle(
        _scoreMeta,
        score.isAcceptableOrUnknown(data['score']!, _scoreMeta),
      );
    } else if (isInserting) {
      context.missing(_scoreMeta);
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    } else if (isInserting) {
      context.missing(_activeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TestModel map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TestModel(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      email: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}email'],
      )!,
      bio: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bio'],
      )!,
      score: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}score'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
      createdAt: $TestModelsTable.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      tags: $TestModelsTable.$convertertags.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}tags'],
        )!,
      ),
      metadata: $TestModelsTable.$convertermetadata.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}metadata'],
        )!,
      ),
    );
  }

  @override
  $TestModelsTable createAlias(String alias) {
    return $TestModelsTable(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const _UtcDateTimeConverter();
  static TypeConverter<List<String>, String> $convertertags =
      const _StringListConverter();
  static TypeConverter<Map<String, String>, String> $convertermetadata =
      const _StringMapConverter();
}

class TestModelsCompanion extends UpdateCompanion<TestModel> {
  final Value<String> id;
  final Value<int> sequence;
  final Value<String> name;
  final Value<String> email;
  final Value<String> bio;
  final Value<double> score;
  final Value<bool> active;
  final Value<DateTime> createdAt;
  final Value<List<String>> tags;
  final Value<Map<String, String>> metadata;
  final Value<int> rowid;
  const TestModelsCompanion({
    this.id = const Value.absent(),
    this.sequence = const Value.absent(),
    this.name = const Value.absent(),
    this.email = const Value.absent(),
    this.bio = const Value.absent(),
    this.score = const Value.absent(),
    this.active = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.tags = const Value.absent(),
    this.metadata = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TestModelsCompanion.insert({
    required String id,
    required int sequence,
    required String name,
    required String email,
    required String bio,
    required double score,
    required bool active,
    required DateTime createdAt,
    required List<String> tags,
    required Map<String, String> metadata,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sequence = Value(sequence),
       name = Value(name),
       email = Value(email),
       bio = Value(bio),
       score = Value(score),
       active = Value(active),
       createdAt = Value(createdAt),
       tags = Value(tags),
       metadata = Value(metadata);
  static Insertable<TestModel> custom({
    Expression<String>? id,
    Expression<int>? sequence,
    Expression<String>? name,
    Expression<String>? email,
    Expression<String>? bio,
    Expression<double>? score,
    Expression<bool>? active,
    Expression<int>? createdAt,
    Expression<String>? tags,
    Expression<String>? metadata,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sequence != null) 'sequence': sequence,
      if (name != null) 'name': name,
      if (email != null) 'email': email,
      if (bio != null) 'bio': bio,
      if (score != null) 'score': score,
      if (active != null) 'active': active,
      if (createdAt != null) 'created_at': createdAt,
      if (tags != null) 'tags': tags,
      if (metadata != null) 'metadata': metadata,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TestModelsCompanion copyWith({
    Value<String>? id,
    Value<int>? sequence,
    Value<String>? name,
    Value<String>? email,
    Value<String>? bio,
    Value<double>? score,
    Value<bool>? active,
    Value<DateTime>? createdAt,
    Value<List<String>>? tags,
    Value<Map<String, String>>? metadata,
    Value<int>? rowid,
  }) {
    return TestModelsCompanion(
      id: id ?? this.id,
      sequence: sequence ?? this.sequence,
      name: name ?? this.name,
      email: email ?? this.email,
      bio: bio ?? this.bio,
      score: score ?? this.score,
      active: active ?? this.active,
      createdAt: createdAt ?? this.createdAt,
      tags: tags ?? this.tags,
      metadata: metadata ?? this.metadata,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (email.present) {
      map['email'] = Variable<String>(email.value);
    }
    if (bio.present) {
      map['bio'] = Variable<String>(bio.value);
    }
    if (score.present) {
      map['score'] = Variable<double>(score.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        $TestModelsTable.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (tags.present) {
      map['tags'] = Variable<String>(
        $TestModelsTable.$convertertags.toSql(tags.value),
      );
    }
    if (metadata.present) {
      map['metadata'] = Variable<String>(
        $TestModelsTable.$convertermetadata.toSql(metadata.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TestModelsCompanion(')
          ..write('id: $id, ')
          ..write('sequence: $sequence, ')
          ..write('name: $name, ')
          ..write('email: $email, ')
          ..write('bio: $bio, ')
          ..write('score: $score, ')
          ..write('active: $active, ')
          ..write('createdAt: $createdAt, ')
          ..write('tags: $tags, ')
          ..write('metadata: $metadata, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class _$TestModelInsertable implements Insertable<TestModel> {
  TestModel _object;
  _$TestModelInsertable(this._object);
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    return TestModelsCompanion(
      id: Value(_object.id),
      sequence: Value(_object.sequence),
      name: Value(_object.name),
      email: Value(_object.email),
      bio: Value(_object.bio),
      score: Value(_object.score),
      active: Value(_object.active),
      createdAt: Value(_object.createdAt),
      tags: Value(_object.tags),
      metadata: Value(_object.metadata),
    ).toColumns(false);
  }
}

extension TestModelToInsertable on TestModel {
  _$TestModelInsertable toInsertable() {
    return _$TestModelInsertable(this);
  }
}

abstract class _$TestDatabase extends GeneratedDatabase {
  _$TestDatabase(QueryExecutor e) : super(e);
  $TestDatabaseManager get managers => $TestDatabaseManager(this);
  late final $TestModelsTable testModels = $TestModelsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [testModels];
}

typedef $$TestModelsTableCreateCompanionBuilder =
    TestModelsCompanion Function({
      required String id,
      required int sequence,
      required String name,
      required String email,
      required String bio,
      required double score,
      required bool active,
      required DateTime createdAt,
      required List<String> tags,
      required Map<String, String> metadata,
      Value<int> rowid,
    });
typedef $$TestModelsTableUpdateCompanionBuilder =
    TestModelsCompanion Function({
      Value<String> id,
      Value<int> sequence,
      Value<String> name,
      Value<String> email,
      Value<String> bio,
      Value<double> score,
      Value<bool> active,
      Value<DateTime> createdAt,
      Value<List<String>> tags,
      Value<Map<String, String>> metadata,
      Value<int> rowid,
    });

class $$TestModelsTableFilterComposer
    extends Composer<_$TestDatabase, $TestModelsTable> {
  $$TestModelsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bio => $composableBuilder(
    column: $table.bio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String> get tags =>
      $composableBuilder(
        column: $table.tags,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<
    Map<String, String>,
    Map<String, String>,
    String
  >
  get metadata => $composableBuilder(
    column: $table.metadata,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );
}

class $$TestModelsTableOrderingComposer
    extends Composer<_$TestDatabase, $TestModelsTable> {
  $$TestModelsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bio => $composableBuilder(
    column: $table.bio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get metadata => $composableBuilder(
    column: $table.metadata,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TestModelsTableAnnotationComposer
    extends Composer<_$TestDatabase, $TestModelsTable> {
  $$TestModelsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get email =>
      $composableBuilder(column: $table.email, builder: (column) => column);

  GeneratedColumn<String> get bio =>
      $composableBuilder(column: $table.bio, builder: (column) => column);

  GeneratedColumn<double> get score =>
      $composableBuilder(column: $table.score, builder: (column) => column);

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Map<String, String>, String> get metadata =>
      $composableBuilder(column: $table.metadata, builder: (column) => column);
}

class $$TestModelsTableTableManager
    extends
        RootTableManager<
          _$TestDatabase,
          $TestModelsTable,
          TestModel,
          $$TestModelsTableFilterComposer,
          $$TestModelsTableOrderingComposer,
          $$TestModelsTableAnnotationComposer,
          $$TestModelsTableCreateCompanionBuilder,
          $$TestModelsTableUpdateCompanionBuilder,
          (
            TestModel,
            BaseReferences<_$TestDatabase, $TestModelsTable, TestModel>,
          ),
          TestModel,
          PrefetchHooks Function()
        > {
  $$TestModelsTableTableManager(_$TestDatabase db, $TestModelsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TestModelsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TestModelsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TestModelsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> sequence = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> email = const Value.absent(),
                Value<String> bio = const Value.absent(),
                Value<double> score = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<List<String>> tags = const Value.absent(),
                Value<Map<String, String>> metadata = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TestModelsCompanion(
                id: id,
                sequence: sequence,
                name: name,
                email: email,
                bio: bio,
                score: score,
                active: active,
                createdAt: createdAt,
                tags: tags,
                metadata: metadata,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int sequence,
                required String name,
                required String email,
                required String bio,
                required double score,
                required bool active,
                required DateTime createdAt,
                required List<String> tags,
                required Map<String, String> metadata,
                Value<int> rowid = const Value.absent(),
              }) => TestModelsCompanion.insert(
                id: id,
                sequence: sequence,
                name: name,
                email: email,
                bio: bio,
                score: score,
                active: active,
                createdAt: createdAt,
                tags: tags,
                metadata: metadata,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TestModelsTable, TestModel>(table),
                  BaseReferences<_$TestDatabase, $TestModelsTable, TestModel>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TestModelsTableProcessedTableManager =
    ProcessedTableManager<
      _$TestDatabase,
      $TestModelsTable,
      TestModel,
      $$TestModelsTableFilterComposer,
      $$TestModelsTableOrderingComposer,
      $$TestModelsTableAnnotationComposer,
      $$TestModelsTableCreateCompanionBuilder,
      $$TestModelsTableUpdateCompanionBuilder,
      (TestModel, BaseReferences<_$TestDatabase, $TestModelsTable, TestModel>),
      TestModel,
      PrefetchHooks Function()
    >;

class $TestDatabaseManager {
  final _$TestDatabase _db;
  $TestDatabaseManager(this._db);
  $$TestModelsTableTableManager get testModels =>
      $$TestModelsTableTableManager(_db, _db.testModels);
}
