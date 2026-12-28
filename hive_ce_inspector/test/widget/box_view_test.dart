import 'dart:async';
import 'dart:typed_data';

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

    testWidgets(
      'formats Uint8List with byte count and skips stringifying bytes during search',
      (tester) async {
        _setDesktopSurface(tester);
        final client = _FakeConnectClient();
        addTearDown(client.dispose);

        final data = BoxData(
          name: 'bytesBox',
          loaded: true,
          open: true,
          frames: {
            'bytesKey': InspectorFrame(
              key: 'bytesKey',
              value: Uint8List.fromList([255, 1, 2, 3]),
            ),
          },
        );

        await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
        await tester.pumpAndSettle();

        expect(find.text('[Bytes (4)]'), findsOneWidget);

        // Searching for a raw byte value should not match Uint8List contents
        await tester.enterText(find.byType(TextField), '255');
        await tester.pumpAndSettle();
        expect(find.text('[Bytes (4)]'), findsNothing);
        expect(find.text('No data to display'), findsOneWidget);
      },
    );

    testWidgets(
      'skips nested Uint8List bytes when searching and highlighting RawObject rows',
      (tester) async {
        _setDesktopSurface(tester);
        final client = _FakeConnectClient();
        addTearDown(client.dispose);

        final data = BoxData(
          name: 'usersBox',
          loaded: true,
          open: true,
          frames: {
            'u12': InspectorFrame(
              key: 'u12',
              value: RawObject('User', [
                const RawField('name', 'Alice'),
                RawField('avatar', Uint8List.fromList([12, 13, 14])),
                RawField('meta', {
                  'raw': [
                    Uint8List.fromList([12, 13, 14]),
                  ],
                }),
              ]),
            ),
          },
        );

        await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
        await tester.pumpAndSettle();

        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('[Bytes (3)]'), findsOneWidget);

        // Searching raw byte values nested in RawObject/Map/Iterable should not match
        await tester.enterText(find.byType(TextField), '12, 13, 14');
        await tester.pumpAndSettle();
        expect(find.text('Alice'), findsNothing);
        expect(find.text('No data to display'), findsOneWidget);

        // Matching by key renders the row without highlighting Uint8List cells
        await tester.enterText(find.byType(TextField), '12');
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DataCellContent>(
                find.ancestor(
                  of: find.text('[Bytes (3)]'),
                  matching: find.byType(DataCellContent),
                ),
              )
              .highlighted,
          isFalse,
        );
        expect(
          tester
              .widget<DataCellContent>(
                find.ancestor(
                  of: find.text('[Map (1)]'),
                  matching: find.byType(DataCellContent),
                ),
              )
              .highlighted,
          isFalse,
        );

        // Searching a string field on the same RawObject still matches
        await tester.enterText(find.byType(TextField), 'ali');
        await tester.pumpAndSettle();
        expect(find.text('Alice'), findsOneWidget);
        expect(
          tester
              .widget<DataCellContent>(
                find.ancestor(
                  of: find.text('Alice'),
                  matching: find.byType(DataCellContent),
                ),
              )
              .highlighted,
          isTrue,
        );
      },
    );

    testWidgets('mounts FrameLoader only once per lazy row across columns', (
      tester,
    ) async {
      _setDesktopSurface(tester);
      final loadedKeys = <Object>[];
      final client = _FakeConnectClient(
        onLoadValue: (name, frame) async => loadedKeys.add(frame.key),
      );
      addTearDown(client.dispose);

      final data = BoxData(
        name: 'lazyBox',
        loaded: true,
        open: true,
        frames: const {
          'loadedRow': InspectorFrame(
            key: 'loadedRow',
            value: RawObject('Person', [
              RawField('name', 'Alice'),
              RawField('age', 30),
            ]),
          ),
          'lazyRow': InspectorFrame(key: 'lazyRow', value: null, lazy: true),
        },
      );

      await tester.pumpWidget(_wrap(BoxView(client: client, data: data)));
      await tester.pump();

      // Only the lazy row's first value column mounts a FrameLoader
      expect(find.byType(FrameLoader), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 250));
      expect(loadedKeys, ['lazyRow']);
    });
  });
}

class _FakeConnectClient implements ConnectClient {
  final _boxRegisteredController = StreamController<String>.broadcast();
  final _boxUnregisteredController = StreamController<String>.broadcast();
  final _boxEventController = StreamController<BoxEventPayload>.broadcast();
  final Future<void> Function(String name, InspectorFrame frame)? _onLoadValue;

  _FakeConnectClient({
    Future<void> Function(String name, InspectorFrame frame)? onLoadValue,
  }) : _onLoadValue = onLoadValue;

  @override
  Stream<String> get boxRegistered => _boxRegisteredController.stream;

  @override
  Stream<String> get boxUnregistered => _boxUnregisteredController.stream;

  @override
  Stream<BoxEventPayload> get boxEvent => _boxEventController.stream;

  @override
  Future<List<InspectorFrame>> getBoxFrames(String name) async => const [];

  @override
  Future<void> loadValue(String name, InspectorFrame frame) async {
    await _onLoadValue?.call(name, frame);
  }

  @override
  void dispose() {
    unawaited(_boxRegisteredController.close());
    unawaited(_boxUnregisteredController.close());
    unawaited(_boxEventController.close());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
