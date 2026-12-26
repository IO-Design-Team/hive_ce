import 'package:test/test.dart';

import '../util/is_browser/is_browser.dart';
import 'integration.dart';

Future _performTest(bool lazy, {required TestType type}) async {
  final amount = isBrowser ? 10 : 100;
  var (hive, box) = await openBox(lazy, type: type);
  await box.put('deleted', 'value');

  // Overwrite the same key to also reach the compaction threshold
  final writes = <Future>[
    for (var i = 0; i < amount; i++) box.put('key', 'value$i'),
    box.delete('deleted'),
  ];
  final closed = box.close();
  await Future.wait(writes);
  await closed;

  box = await hive.reopenBox(box);
  expect(await box.get('key'), 'value${amount - 1}');
  expect(await box.get('deleted'), null);

  final cleared = box.clear();
  final closedAfterClear = box.close();
  expect(await cleared, 1);
  await closedAfterClear;

  box = await hive.reopenBox(box);
  expect(await box.get('key'), null);
  await box.close();
}

void main() {
  hiveIntegrationTest((type) {
    group(
      'close box with pending writes',
      () {
        test('normal box', () => _performTest(false, type: type));

        test('lazy box', () => _performTest(true, type: type));
      },
      timeout: longTimeout,
    );
  });
}
