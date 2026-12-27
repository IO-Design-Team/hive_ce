import 'dart:async';
import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/connect/hive_connect.dart';
import 'package:hive_ce/src/connect/hive_connect_api.dart';
import 'package:hive_ce/src/connect/inspectable_box.dart';
import 'package:hive_ce/src/hive_impl.dart';
import 'package:hive_ce/src/isolate/isolated_hive_impl/isolated_hive_impl.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:meta/meta.dart';
import 'package:test/test.dart';

import '../../integration/isolate_test.dart';
import '../../util/is_browser/is_browser.dart';
import '../common.dart';

void main() {
  group('HiveConnect', () {
    Future<HiveImpl> initHive() async {
      final hive = HiveImpl();
      addTearDown(hive.close);

      final dir = isBrowser ? null : await getTempDir();
      hive.init(dir?.path);
      return hive;
    }

    Future<IsolatedHiveImpl> initIsolatedHive() async {
      final hive = IsolatedHiveImpl();
      addTearDown(hive.close);

      final dir = isBrowser ? null : await getTempDir();
      await hive.init(dir?.path, isolateNameServer: StubIns());
      return hive;
    }

    test('listBoxes', () async {
      expect(HiveConnect.listBoxes(null), []);

      final hive = await initHive();
      await hive.openBox('box');
      await hive.openLazyBox('lazybox');

      final isolatedHive = await initIsolatedHive();
      await isolatedHive.openBox('isolatedbox');
      await isolatedHive.openLazyBox('isolatedlazybox');

      expect(
        HiveConnect.listBoxes(null),
        [
          'box',
          'lazybox',
          'isolatedbox',
          'isolatedlazybox',
        ],
      );
    });

    test('getBoxFrames', () async {
      final hive = await initHive();
      final box = await hive.openBox('box');
      await box.put('key1', 'value1');
      await box.put('key2', 'value2');

      final frames = await HiveConnect.getBoxFrames({'name': 'box'});
      expect(frames, hasLength(2));

      final isolatedHive = await initIsolatedHive();
      final isolatedBox = await isolatedHive.openBox('isolatedbox');
      await isolatedBox.put('key1', 'value1');
      await isolatedBox.put('key2', 'value2');

      final isolatedFrames =
          await HiveConnect.getBoxFrames({'name': 'isolatedbox'});
      expect(isolatedFrames, hasLength(2));
    });

    test('loadValue', () async {
      final hive = await initHive();
      final box = await hive.openBox('box');
      await box.put('key1', 'value1');

      final value = await HiveConnect.loadValue({'name': 'box', 'key': 'key1'});
      expect(value, isNotEmpty);
    });

    test('boxEvent', () async {
      final hive = await initHive();
      final box = await hive.openBox('box');

      HiveConnect.listBoxes(null);

      // Trigger a box event
      await box.put('key1', 'value1');
      await box.delete('key1');
    });

    test('BoxEventPayload serializes nested frame and round-trips through JSON',
        () {
      const payload = BoxEventPayload(
        box: 'myBox',
        frame: InspectorFrame(
          key: 'k1',
          value: [1, 2, 3],
          lazy: false,
          deleted: false,
        ),
      );

      final json = payload.toJson();
      expect(json['frame'], isA<Map<String, dynamic>>());

      final encoded = jsonEncode(json);
      final decoded = BoxEventPayload.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      expect(decoded.box, 'myBox');
      expect(decoded.frame.key, 'k1');
      expect(decoded.frame.value, [1, 2, 3]);
      expect(decoded.frame.lazy, false);
      expect(decoded.frame.deleted, false);

      const deletedPayload = BoxEventPayload(
        box: 'myBox',
        frame: InspectorFrame(key: 'k1', value: null, deleted: true),
      );
      final decodedDeleted = BoxEventPayload.fromJson(
        jsonDecode(jsonEncode(deletedPayload.toJson())) as Map<String, dynamic>,
      );
      expect(decodedDeleted.frame.deleted, true);
      expect(decodedDeleted.frame.value, isNull);
    });

    test('getBoxFrames leaves lazy frames with null value and subscribes',
        () async {
      final hive = await initHive();
      final lazyBox = await hive.openLazyBox('lazybox');
      await lazyBox.put('key1', 'value1');

      final frames = await HiveConnect.getBoxFrames({'name': 'lazybox'});
      expect(frames, hasLength(1));
      expect(frames.single.key, 'key1');
      expect(frames.single.lazy, isTrue);
      expect(frames.single.value, isNull);

      final fakeBox = _FakeInspectableBox(
        'lazyWatchBox',
        frames: const [InspectorFrame(key: 'lazyKey', value: null, lazy: true)],
      );
      addTearDown(() async {
        HiveConnect.unregisterBox(fakeBox);
        await fakeBox.dispose();
      });

      HiveConnect.registerBox(fakeBox);
      expect(fakeBox.hasListener, isFalse);

      final fakeFrames =
          await HiveConnect.getBoxFrames({'name': 'lazyWatchBox'});
      expect(fakeFrames, hasLength(1));
      expect(fakeFrames.single.lazy, isTrue);
      expect(fakeFrames.single.value, isNull);
      expect(fakeBox.hasListener, isTrue);
    });

    test('boxEvent swallows serialization errors and handles deletes safely',
        () async {
      final fakeBox = _FakeInspectableBox('eventErrorBox');
      addTearDown(() async {
        HiveConnect.unregisterBox(fakeBox);
        await fakeBox.dispose();
      });

      final uncaughtErrors = <Object>[];
      await runZonedGuarded(() async {
        HiveConnect.registerBox(fakeBox);
        await HiveConnect.getBoxFrames({'name': 'eventErrorBox'});

        fakeBox.emit(BoxEvent('deletedKey', null, true));
        fakeBox.emit(BoxEvent('badKey', Object(), false));
        await Future<void>.delayed(Duration.zero);
      }, (error, _) {
        uncaughtErrors.add(error);
      });

      expect(uncaughtErrors, isEmpty);
    });
  });
}

@immutable
class _FakeInspectableBox implements InspectableBox {
  @override
  final String name;

  @override
  final TypeRegistry typeRegistry = TypeRegistryImpl();

  final List<InspectorFrame> _frames;
  final _controller = StreamController<BoxEvent>.broadcast();

  _FakeInspectableBox(this.name, {List<InspectorFrame> frames = const []})
      : _frames = frames;

  bool get hasListener => _controller.hasListener;

  void emit(BoxEvent event) => _controller.add(event);

  Future<void> dispose() => _controller.close();

  @override
  Future<Iterable<InspectorFrame>> getFrames() async => _frames;

  @override
  FutureOr<Object?> get(Object key) => null;

  @override
  Stream<BoxEvent> watch() => _controller.stream;
}
