@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:hive_ce/src/backend/js/native/utils.dart';
import 'package:test/test.dart';
import 'package:web/web.dart';

Future<IDBDatabase> _openDb() {
  final request = window.self.indexedDB.open('utilsTestBox', 1);
  request.onupgradeneeded = (IDBVersionChangeEvent e) {
    final db = (e.target as IDBOpenDBRequest).result as IDBDatabase;
    if (!db.objectStoreNames.contains('box')) {
      db.createObjectStore('box');
    }
  }.toJS;
  return request.asFuture<IDBDatabase>();
}

IDBTransaction _txn(IDBDatabase db, [String mode = 'readwrite']) =>
    db.transaction('box'.toJS, mode);

Future<String?> _get(IDBDatabase db, String key) async {
  final value = await _txn(db, 'readonly')
      .objectStore('box')
      .get(key.toJS)
      .asFuture<JSString?>();
  return value?.toDart;
}

void main() async {
  final db = await _openDb();

  group('IDBRequestExtension', () {
    setUp(() => _txn(db).objectStore('box').clear().asFuture());

    group('.asFuture()', () {
      test(
        'supports multiple callers and preserves existing onsuccess handler',
        () async {
          await _txn(db)
              .objectStore('box')
              .put('value'.toJS, 'key'.toJS)
              .asFuture();

          final request =
              _txn(db, 'readonly').objectStore('box').get('key'.toJS);
          var onSuccessCalled = false;
          request.onsuccess = (Event _) {
            onSuccessCalled = true;
          }.toJS;

          final results = await Future.wait([
            request.asFuture<JSString?>(),
            request.asFuture<JSString?>(),
          ]);
          expect(onSuccessCalled, isTrue);
          expect(results.map((e) => e?.toDart), ['value', 'value']);
        },
      );

      test(
        'supports multiple callers and preserves existing onerror handler',
        () async {
          await _txn(db)
              .objectStore('box')
              .put('first'.toJS, 'dup'.toJS)
              .asFuture();

          final txn = _txn(db);
          final request = txn.objectStore('box').add('second'.toJS, 'dup'.toJS);
          var onErrorCalled = false;
          request.onerror = (Event e) {
            e.preventDefault();
            onErrorCalled = true;
          }.toJS;

          final constraintError = isA<DOMException>()
              .having((e) => e.name, 'name', 'ConstraintError');
          await Future.wait([
            expectLater(request.asFuture(), throwsA(constraintError)),
            expectLater(request.asFuture(), throwsA(constraintError)),
          ]);
          await txn.asFuture();
          expect(onErrorCalled, isTrue);
        },
      );
    });
  });

  group('IDBTransactionExtension', () {
    setUp(() => _txn(db).objectStore('box').clear().asFuture());

    group('.asFuture()', () {
      test('completes on commit', () async {
        final txn = _txn(db);
        txn.objectStore('box').put('value'.toJS, 'key'.toJS);
        await txn.asFuture();

        expect(await _get(db, 'key'), 'value');
      });

      test(
        'supports multiple callers and preserves existing oncomplete handler',
        () async {
          final txn = _txn(db);
          var onCompleteCalled = false;
          txn.oncomplete = (Event _) {
            onCompleteCalled = true;
          }.toJS;
          txn.objectStore('box').put('value'.toJS, 'key'.toJS);

          await Future.wait([txn.asFuture(), txn.asFuture()]);
          expect(onCompleteCalled, isTrue);
          expect(await _get(db, 'key'), 'value');
        },
      );

      test('fails with request error on abort', () async {
        final txn = _txn(db);
        txn.objectStore('box')
          ..add('first'.toJS, 'dup'.toJS)
          ..add('second'.toJS, 'dup'.toJS);

        await expectLater(
          txn.asFuture(),
          throwsA(
            isA<DOMException>()
                .having((e) => e.name, 'name', 'ConstraintError'),
          ),
        );
        expect(await _get(db, 'dup'), isNull);
      });

      test(
        'supports multiple callers and preserves existing onabort handler',
        () async {
          final txn = _txn(db);
          var onAbortCalled = false;
          txn.onabort = (Event _) {
            onAbortCalled = true;
          }.toJS;
          txn.objectStore('box')
            ..add('first'.toJS, 'dup'.toJS)
            ..add('second'.toJS, 'dup'.toJS);

          final constraintError = isA<DOMException>()
              .having((e) => e.name, 'name', 'ConstraintError');
          await Future.wait([
            expectLater(txn.asFuture(), throwsA(constraintError)),
            expectLater(txn.asFuture(), throwsA(constraintError)),
          ]);
          expect(onAbortCalled, isTrue);
        },
      );

      test('fails with StateError when manually aborted', () async {
        final txn = _txn(db);
        final future = txn.asFuture();
        txn.abort();

        await expectLater(future, throwsStateError);
      });
    });

    group('.run()', () {
      test('commits action', () async {
        final txn = _txn(db);
        await txn.run(() {
          txn.objectStore('box')
            ..put('v1'.toJS, 'k1'.toJS)
            ..put('v2'.toJS, 'k2'.toJS);
        });

        expect(await _get(db, 'k1'), 'v1');
        expect(await _get(db, 'k2'), 'v2');
      });

      test('aborts and rethrows on sync error', () async {
        await _txn(db)
            .objectStore('box')
            .put('before'.toJS, 'key'.toJS)
            .asFuture();

        final txn = _txn(db);
        await expectLater(
          txn.run(() {
            txn.objectStore('box').put('after'.toJS, 'key'.toJS);
            throw StateError('sync failure');
          }),
          throwsStateError,
        );
        expect(await _get(db, 'key'), 'before');
      });
    });
  });
}
