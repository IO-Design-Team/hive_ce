import 'dart:convert';
import 'dart:typed_data';

import 'package:objectbox/objectbox.dart';
import 'package:storage_benchmark/test_model.dart';

@Entity()
class TestEntity {
  @Id()
  var obxId = 0;

  @Unique(onConflict: ConflictStrategy.replace)
  final String key;
  final int sequence;
  final String name;
  final String email;
  final String bio;
  final double score;
  final bool active;

  @Property(type: PropertyType.date)
  final DateTime createdAt;

  final List<String> tags;
  final String metadataJson;

  TestEntity({
    required this.key,
    required this.sequence,
    required this.name,
    required this.email,
    required this.bio,
    required this.score,
    required this.active,
    required this.createdAt,
    required this.tags,
    required this.metadataJson,
  });

  TestEntity.fromModel(TestModel model)
    : key = model.id,
      sequence = model.sequence,
      name = model.name,
      email = model.email,
      bio = model.bio,
      score = model.score,
      active = model.active,
      createdAt = model.createdAt,
      tags = model.tags,
      metadataJson = jsonEncode(model.metadata);

  TestModel toModel() => TestModel(
    id: key,
    sequence: sequence,
    name: name,
    email: email,
    bio: bio,
    score: score,
    active: active,
    createdAt: createdAt.toUtc(),
    tags: tags,
    metadata: (jsonDecode(metadataJson) as Map).cast<String, String>(),
  );
}

@Entity()
class LargeValueEntity {
  @Id()
  var id = 0;

  final Uint8List value;

  LargeValueEntity(this.value);
}
