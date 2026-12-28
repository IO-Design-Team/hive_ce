import 'dart:async';

import 'package:devtools_app_shared/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_inspector/model/box_data.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/widget/box_view.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: themeFor(
      isDarkTheme: false,
      ideTheme: IdeTheme(),
      theme: ThemeData(),
    ),
    home: Scaffold(body: child),
  );
}

void _setDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('BoxView', () {
    testWidgets('shows closed, loading, and empty states', (tester) async {
      _setDesktopSurface(tester);
      final client = _FakeConnectClient();
      addTearDown(client.dispose);

      await tester.pumpWidget(
        _wrap(
          BoxView(
            client: client,
            data: BoxData(name: 'box1', loaded: false, open: false),
          ),
        ),
      );
      expect(find.text('Box is closed'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          BoxView(
            client: client,
            data: BoxData(name: 'box1', loaded: false, open: true),
          ),
        ),
      );
      expect(find.text('Box is loading...'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          BoxView(
            client: client,
            data: BoxData(
              name: 'box1',
              loaded: true,
              open: true,
              frames: const {},
            ),
          ),
        ),
      );
      expect(find.text('Box is empty'), findsOneWidget);
    });

    testWidgets(
      'renders heterogeneous rows (RawObject + primitive) without RangeError',
      (tester) async {
        _setDesktopSurface(tester);
        final client = _FakeConnectClient();
        addTearDown(client.dispose);

        final data = BoxData(
          name: 'mixedBox',
          loaded: true,
          open: true,
          frames: const {
            'k1': InspectorFrame(
              key: 'k1',
              value: RawObject('Person', [
                RawField('name', 'Alice'),
                RawField('age', 30),
              ]),
            ),
            'k2': InspectorFrame(key: 'k2', value: 'plainValue'),
          },
        );

        await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('value'), findsOneWidget);
        expect(find.text('{Person}'), findsOneWidget);
        expect(find.text('plainValue'), findsOneWidget);
      },
    );

    testWidgets(
      'looks up RawObject fields by name across rows with differing field sets',
      (tester) async {
        _setDesktopSurface(tester);
        final client = _FakeConnectClient();
        addTearDown(client.dispose);

        final data = BoxData(
          name: 'peopleBox',
          loaded: true,
          open: true,
          frames: const {
            'k1': InspectorFrame(
              key: 'k1',
              value: RawObject('Person', [RawField('name', 'Alice')]),
            ),
            'k2': InspectorFrame(
              key: 'k2',
              value: RawObject('Person', [
                RawField('age', 42),
                RawField('name', 'Bob'),
              ]),
            ),
          },
        );

        await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('name'), findsOneWidget);
        expect(find.text('age'), findsOneWidget);
        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Bob'), findsOneWidget);
        expect(find.text('42'), findsOneWidget);
      },
    );

    testWidgets(
      'supports Map drill-down and shows counts for Map and Iterable cells',
      (tester) async {
        _setDesktopSurface(tester);
        final client = _FakeConnectClient();
        addTearDown(client.dispose);

        final data = BoxData(
          name: 'collectionsBox',
          loaded: true,
          open: true,
          frames: const {
            'mapKey': InspectorFrame(
              key: 'mapKey',
              value: {'foo': 'bar', 'baz': 1},
            ),
            'emptyMapKey': InspectorFrame(key: 'emptyMapKey', value: {}),
            'listKey': InspectorFrame(key: 'listKey', value: ['a', 'b', 'c']),
          },
        );

        await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
        await tester.pumpAndSettle();

        expect(find.text('[Map (2)]'), findsOneWidget);
        expect(find.text('[Empty Map]'), findsOneWidget);
        expect(find.text('[Iterable (3)]'), findsOneWidget);

        // Tap Map cell to drill down into its entries
        await tester.tap(find.text('[Map (2)]'));
        await tester.pumpAndSettle();

        expect(find.text('mapKey.value'), findsOneWidget);
        expect(find.text('foo'), findsOneWidget);
        expect(find.text('bar'), findsOneWidget);
        expect(find.text('baz'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
      },
    );
  });
}

class _FakeConnectClient implements ConnectClient {
  final _boxRegisteredController = StreamController<String>.broadcast();
  final _boxUnregisteredController = StreamController<String>.broadcast();
  final _boxEventController = StreamController<BoxEventPayload>.broadcast();

  @override
  Stream<String> get boxRegistered => _boxRegisteredController.stream;

  @override
  Stream<String> get boxUnregistered => _boxUnregisteredController.stream;

  @override
  Stream<BoxEventPayload> get boxEvent => _boxEventController.stream;

  @override
  Future<List<InspectorFrame>> getBoxFrames(String name) async => const [];

  @override
  Future<void> loadValue(String name, InspectorFrame frame) async {}

  @override
  void dispose() {
    unawaited(_boxRegisteredController.close());
    unawaited(_boxUnregisteredController.close());
    unawaited(_boxEventController.close());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
