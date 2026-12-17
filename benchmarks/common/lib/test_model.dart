import 'package:meta/meta.dart';

String testKey(int index) => 'item_${index.toString().padLeft(5, '0')}';

List<TestModel> testModels(int count) =>
    List.generate(count, TestModel.withIndex);

Map<String, TestModel> testModelMap(List<TestModel> values) => {
  for (final value in values) value.id: value,
};

/// Returns [sampleCount] distinct keys distributed across [totalCount] entries.
List<String> sampleKeys(int sampleCount, int totalCount) => List.generate(
  sampleCount,
  (index) => testKey((index * 7919) % totalCount),
  growable: false,
);

@immutable
class TestModel {
  final String id;
  final int sequence;
  final String name;
  final String email;
  final String bio;
  final double score;
  final bool active;
  final DateTime createdAt;
  final List<String> tags;
  final Map<String, String> metadata;

  const TestModel({
    required this.id,
    required this.sequence,
    required this.name,
    required this.email,
    required this.bio,
    required this.score,
    required this.active,
    required this.createdAt,
    required this.tags,
    required this.metadata,
  });

  TestModel.withIndex(int index)
    : id = testKey(index),
      sequence = index,
      name = 'User ${index.toString().padLeft(5, '0')} \u2014 Profile',
      email = 'user_$index@example.com',
      bio =
          'Benchmark record #$index storing structured user profile fields, '
          'tags, and metadata for cross-database evaluation.',
      score = (index % 1000) * 0.25,
      active = index.isEven,
      createdAt = DateTime.utc(2026).add(Duration(minutes: index)),
      tags = ['dart', 'flutter', 'storage', 'tier_${index % 5}'],
      metadata = {
        'role': index % 3 == 0 ? 'admin' : 'member',
        'region': 'us-east-${index % 4}',
        'cohort': 'batch_${index % 10}',
      };

  factory TestModel.fromJson(Map<String, Object?> json) => TestModel(
    id: json['id'] as String,
    sequence: (json['sequence'] as num).toInt(),
    name: json['name'] as String,
    email: json['email'] as String,
    bio: json['bio'] as String,
    score: (json['score'] as num).toDouble(),
    active: json['active'] as bool,
    createdAt: DateTime.fromMicrosecondsSinceEpoch(
      (json['createdAt'] as num).toInt(),
      isUtc: true,
    ),
    tags: (json['tags'] as List).cast<String>(),
    metadata: (json['metadata'] as Map).cast<String, String>(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'sequence': sequence,
    'name': name,
    'email': email,
    'bio': bio,
    'score': score,
    'active': active,
    'createdAt': createdAt.microsecondsSinceEpoch,
    'tags': tags,
    'metadata': metadata,
  };
}
