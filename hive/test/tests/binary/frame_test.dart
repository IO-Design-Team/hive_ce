import 'package:hive_ce/src/binary/frame.dart';
import 'package:test/test.dart';

import '../common.dart';

void main() {
  group('Frame', () {
    group('constructors verifies', () {
      test('int keys', () {
        Frame(0, null);
        Frame.lazy(0);
        Frame.deleted(0);

        Frame(4294967295, null);
        Frame.lazy(4294967295);
        Frame.deleted(4294967295);

        expect(() => Frame(-1, null), throwsHiveError());
        expect(() => Frame.lazy(-1), throwsHiveError());
        expect(() => Frame.deleted(-1), throwsHiveError());

        expect(() => Frame(4294967296, null), throwsHiveError());
        expect(() => Frame.lazy(4294967296), throwsHiveError());
        expect(() => Frame.deleted(4294967296), throwsHiveError());
      });

      test('string keys', () {
        Frame('', null);
        Frame.lazy('');
        Frame.deleted('');

        Frame('a' * 255, null);
        Frame.lazy('a' * 255);
        Frame.deleted('a' * 255);

        Frame('hellö', null);
        Frame.lazy('hellö');
        Frame.deleted('hellö');

        expect(() => Frame('a' * 256, null), throwsHiveError());
        expect(() => Frame.lazy('a' * 256), throwsHiveError());
        expect(() => Frame.deleted('a' * 256), throwsHiveError());

        // Multi-byte UTF-8 keys are limited to 255 UTF-8 bytes
        Frame('é' * 127, null); // 254 bytes (2-byte UTF-8)
        Frame('€' * 85, null); // 255 bytes (3-byte UTF-8)
        Frame('😀' * 63, null); // 252 bytes (4-byte surrogate pairs)

        expect(() => Frame('é' * 128, null), throwsHiveError(['255 UTF-8']));
        expect(() => Frame.lazy('€' * 86), throwsHiveError(['255 UTF-8']));
        expect(() => Frame.deleted('😀' * 64), throwsHiveError(['255 UTF-8']));
      });

      test('non int or string keys', () {
        expect(() => Frame(true, null), throwsHiveError());
        expect(() => Frame(Object(), null), throwsHiveError());
        expect(() => Frame(() => 0, null), throwsHiveError());
        expect(() => Frame(Frame('test', null), null), throwsHiveError());
      });
    });

    test('.toString()', () {
      expect(
        Frame('key', 'val', offset: 1, length: 2).toString(),
        'Frame(key: key, value: val, length: 2, offset: 1)',
      );
      expect(
        Frame.lazy('key', offset: 1, length: 2).toString(),
        'Frame.lazy(key: key, length: 2, offset: 1)',
      );
      expect(
        Frame.deleted('key', length: 2).toString(),
        'Frame.deleted(key: key, length: 2)',
      );
    });
  });
}
