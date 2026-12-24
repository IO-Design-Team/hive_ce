@TestOn('vm')
library;

import 'package:hive_ce/src/hive_impl.dart';
import 'package:test/test.dart';

import '../tests/common.dart';

void main() {
  test('writes queued during clear persist in memory and on disk', () async {
    final dir = await getTempDir();
    final hive = HiveImpl()..init(dir.path);
    addTearDown(hive.close);

    final boxName = generateBoxName();
    var box = await hive.openBox<dynamic>(
      boxName,
      compactionStrategy: (entries, deletedEntries) => false,
      crashRecovery: false,
    );
    await box.put('key', 'v0');
    await box.put('other', 'old');
    await box.add('initial');

    final clearFuture = box.clear();
    final putFuture = box.put('key', 'v1');
    final addFuture = box.add('added');

    expect(box.get('key'), 'v1');
    expect(box.containsKey('other'), false);
    expect(box.get(0), 'added');
    expect(box.length, 2);

    expect(await clearFuture, 3);
    await putFuture;
    expect(await addFuture, 0);

    expect(box.get('key'), 'v1');
    expect(box.containsKey('other'), false);
    expect(box.get(0), 'added');
    expect(box.length, 2);

    await box.close();
    box = await hive.openBox<dynamic>(
      boxName,
      compactionStrategy: (entries, deletedEntries) => false,
      crashRecovery: false,
    );
    expect(box.get('key'), 'v1');
    expect(box.containsKey('other'), false);
    expect(box.get(0), 'added');
    expect(box.length, 2);
  });

  test('failed overwrite queued after clear restores the prior queued write',
      () async {
    final dir = await getTempDir();
    final hive = HiveImpl()..init(dir.path);
    addTearDown(hive.close);

    final boxName = generateBoxName();
    var box = await hive.openBox<dynamic>(
      boxName,
      compactionStrategy: (entries, deletedEntries) => false,
      crashRecovery: false,
    );
    await box.put('k', 'v0');

    final clearFuture = box.clear();
    final validFuture = box.put('k', 'valid');
    final failedFuture = expectLater(
      box.put('k', Object()),
      throwsHiveError(['unknown type']),
    );

    await Future.wait([clearFuture, validFuture, failedFuture]);
    expect(box.get('k'), 'valid');

    await box.close();
    box = await hive.openBox<dynamic>(
      boxName,
      compactionStrategy: (entries, deletedEntries) => false,
      crashRecovery: false,
    );
    expect(box.get('k'), 'valid');
  });
}
