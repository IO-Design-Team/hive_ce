import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce_flutter/src/box_extensions.dart';
import 'package:mockito/mockito.dart';
import 'package:test/test.dart';

mixin _FakeWatchable {
  final controller = StreamController<BoxEvent>.broadcast(sync: true);
  var watchCalls = 0;
  var cancelCalls = 0;

  Stream<BoxEvent> watch({dynamic key}) {
    watchCalls++;
    late StreamController<BoxEvent> subController;
    StreamSubscription<BoxEvent>? forward;
    subController = StreamController<BoxEvent>(
      sync: true,
      onListen: () {
        forward = controller.stream.listen(subController.add);
      },
      onCancel: () {
        cancelCalls++;
        return forward?.cancel();
      },
    );
    return subController.stream;
  }

  void emit(dynamic key, [dynamic value]) {
    controller.add(BoxEvent(key, value, false));
  }

  Future<void> dispose() => controller.close();
}

class _FakeBox<T> extends Fake with _FakeWatchable implements Box<T> {}

class _FakeLazyBox<T> extends Fake with _FakeWatchable implements LazyBox<T> {}

class _FakeIsolatedBox<T> extends Fake
    with _FakeWatchable
    implements IsolatedBox<T> {}

class _FakeIsolatedLazyBox<T> extends Fake
    with _FakeWatchable
    implements IsolatedLazyBox<T> {}

void _testBoxListenable<B, F extends _FakeWatchable>(
  String name, {
  required F Function() createBox,
  required ValueListenable<B> Function(F box, {List<dynamic>? keys})
  createListenable,
}) {
  group(name, () {
    late F box;

    setUp(() {
      box = createBox();
    });

    tearDown(() async {
      await box.dispose();
    });

    test('exposes the box as value and notifies on all keys', () {
      final listenable = createListenable(box);
      expect(listenable.value, same(box));

      var calls = 0;
      void listener() => calls++;
      listenable.addListener(listener);

      box.emit('a', 1);
      box.emit('b', 2);

      expect(calls, 2);
      listenable.removeListener(listener);
    });

    test('keys: [] does not subscribe to watch() and does not notify', () {
      final listenable = createListenable(box, keys: const []);

      var calls = 0;
      void listener() => calls++;
      listenable.addListener(listener);

      box.emit('a', 1);

      expect(box.watchCalls, 0);
      expect(calls, 0);

      listenable.removeListener(listener);
      expect(box.cancelCalls, 0);
    });

    test('keys filter only notifies for matching keys', () {
      final listenable = createListenable(box, keys: const ['a']);

      var calls = 0;
      void listener() => calls++;
      listenable.addListener(listener);

      box.emit('b', 1);
      expect(calls, 0);

      box.emit('a', 2);
      expect(calls, 1);

      box.emit('c', 3);
      expect(calls, 1);

      listenable.removeListener(listener);
    });

    test('handles re-entrant removeListener and addListener safely', () {
      final listenable = createListenable(box);

      var firstCalls = 0;
      var secondCalls = 0;
      var addedCalls = 0;

      void addedListener() => addedCalls++;
      void secondListener() => secondCalls++;
      late VoidCallback firstListener;
      firstListener = () {
        firstCalls++;
        listenable.removeListener(firstListener);
        listenable.addListener(addedListener);
      };

      listenable.addListener(firstListener);
      listenable.addListener(secondListener);

      expect(() => box.emit('a', 1), returnsNormally);
      expect(firstCalls, 1);
      expect(secondCalls, 1);
      expect(addedCalls, 0);

      box.emit('a', 2);
      expect(firstCalls, 1);
      expect(secondCalls, 2);
      expect(addedCalls, 1);

      listenable.removeListener(secondListener);
      listenable.removeListener(addedListener);
    });

    test(
      'cancels watch subscription on last listener removal and re-subscribes',
      () {
        final listenable = createListenable(box);

        var firstCalls = 0;
        var secondCalls = 0;
        void firstListener() => firstCalls++;
        void secondListener() => secondCalls++;

        listenable.addListener(firstListener);
        listenable.addListener(secondListener);
        expect(box.watchCalls, 1);
        expect(box.cancelCalls, 0);

        listenable.removeListener(firstListener);
        expect(box.cancelCalls, 0);

        listenable.removeListener(secondListener);
        expect(box.cancelCalls, 1);

        box.emit('a', 1);
        expect(firstCalls, 0);
        expect(secondCalls, 0);

        listenable.addListener(firstListener);
        expect(box.watchCalls, 2);

        box.emit('a', 2);
        expect(firstCalls, 1);

        listenable.removeListener(firstListener);
        expect(box.cancelCalls, 2);
      },
    );
  });
}

void main() {
  _testBoxListenable<Box<int>, _FakeBox<int>>(
    'BoxX.listenable()',
    createBox: _FakeBox<int>.new,
    createListenable: (box, {keys}) => box.listenable(keys: keys),
  );

  _testBoxListenable<LazyBox<int>, _FakeLazyBox<int>>(
    'LazyBoxX.listenable()',
    createBox: _FakeLazyBox<int>.new,
    createListenable: (box, {keys}) => box.listenable(keys: keys),
  );

  _testBoxListenable<IsolatedBox<int>, _FakeIsolatedBox<int>>(
    'IsolatedBoxX.listenable()',
    createBox: _FakeIsolatedBox<int>.new,
    createListenable: (box, {keys}) => box.listenable(keys: keys),
  );

  _testBoxListenable<IsolatedLazyBox<int>, _FakeIsolatedLazyBox<int>>(
    'IsolatedLazyBoxX.listenable()',
    createBox: _FakeIsolatedLazyBox<int>.new,
    createListenable: (box, {keys}) => box.listenable(keys: keys),
  );
}
