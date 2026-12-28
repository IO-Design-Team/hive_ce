import 'dart:async';

import 'package:devtools_app_shared/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/widget/connected_layout.dart';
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
  group('ConnectedLayout', () {
    testWidgets(
      'buffers events during load, handles deletes, and reloads on re-register',
      (tester) async {
        _setDesktopSurface(tester);

        var loadCount = 0;
        var framesCompleter = Completer<List<InspectorFrame>>();
        final client = _FakeConnectClient(
          onGetBoxFrames: (name) {
            expect(name, 'boxA');
            loadCount++;
            return framesCompleter.future;
          },
        );
        addTearDown(client.dispose);

        await tester.pumpWidget(
          _wrap(ConnectedLayout(client: client, boxes: const ['boxA'])),
        );
        await tester.pumpAndSettle();

        // Select boxA while getBoxFrames is in flight
        await tester.tap(find.text('boxA'));
        await tester.pump();
        expect(loadCount, 1);
        expect(find.text('Box is loading...'), findsOneWidget);

        // Emit boxEvent while getBoxFrames is still in flight
        client.emitBoxEvent(
          const BoxEventPayload(
            box: 'boxA',
            frame: InspectorFrame(key: 'bufferedKey', value: 'bufferedValue'),
          ),
        );
        await tester.pump();

        // Complete initial load -> buffered event must be applied on top
        framesCompleter.complete(const [
          InspectorFrame(key: 'initialKey', value: 'initialValue'),
        ]);
        await tester.pumpAndSettle();

        expect(find.text('initialValue'), findsOneWidget);
        expect(find.text('bufferedValue'), findsOneWidget);

        // Deleted event removes the entry
        client.emitBoxEvent(
          const BoxEventPayload(
            box: 'boxA',
            frame: InspectorFrame(
              key: 'initialKey',
              value: null,
              deleted: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('initialValue'), findsNothing);
        expect(find.text('bufferedValue'), findsOneWidget);

        // Re-registering selected boxA reloads its frames
        framesCompleter = Completer<List<InspectorFrame>>()
          ..complete(const [
            InspectorFrame(key: 'reloadedKey', value: 'reloadedValue'),
          ]);
        client.emitBoxRegistered('boxA');
        await tester.pumpAndSettle();

        expect(loadCount, 2);
        expect(find.text('reloadedValue'), findsOneWidget);
      },
    );

    testWidgets(
      'ignores unknown boxUnregistered and shows entry counts and closed status',
      (tester) async {
        _setDesktopSurface(tester);

        final client = _FakeConnectClient(
          onGetBoxFrames: (name) async => const [
            InspectorFrame(key: 'k1', value: 'v1'),
            InspectorFrame(key: 'k2', value: 'v2'),
          ],
        );
        addTearDown(client.dispose);

        await tester.pumpWidget(
          _wrap(ConnectedLayout(client: client, boxes: const ['boxA'])),
        );
        await tester.pumpAndSettle();

        // Select boxA to load entries and show entry count subtitle
        await tester.tap(find.text('boxA'));
        await tester.pumpAndSettle();
        expect(find.text('2 entries'), findsOneWidget);

        // Unregistering an unknown box is ignored
        client.emitBoxUnregistered('unknownBox');
        await tester.pumpAndSettle();

        expect(find.text('unknownBox'), findsNothing);
        expect(find.text('closed'), findsNothing);

        // Unregistering boxA shows 'closed' subtitle and strikethrough style
        client.emitBoxUnregistered('boxA');
        await tester.pumpAndSettle();

        expect(find.text('closed'), findsOneWidget);
        expect(find.text('2 entries'), findsNothing);
        final titleText = tester.widget<Text>(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.text('boxA'),
          ),
        );
        expect(titleText.style?.decoration, TextDecoration.lineThrough);
      },
    );

    testWidgets(
      'Refresh button reloads open box and hides when box is closed',
      (tester) async {
        _setDesktopSurface(tester);

        var loadCount = 0;
        final client = _FakeConnectClient(
          onGetBoxFrames: (name) async {
            loadCount++;
            return [InspectorFrame(key: 'k$loadCount', value: 'v$loadCount')];
          },
        );
        addTearDown(client.dispose);

        await tester.pumpWidget(
          _wrap(ConnectedLayout(client: client, boxes: const ['boxA'])),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('boxA'));
        await tester.pumpAndSettle();
        expect(loadCount, 1);
        expect(find.text('v1'), findsOneWidget);
        expect(find.text('Refresh'), findsOneWidget);

        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();
        expect(loadCount, 2);
        expect(find.text('v2'), findsOneWidget);

        // When closed, Refresh button is hidden
        client.emitBoxUnregistered('boxA');
        await tester.pumpAndSettle();
        expect(find.text('Refresh'), findsNothing);
      },
    );
  });
}

class _FakeConnectClient implements ConnectClient {
  final _boxRegisteredController = StreamController<String>.broadcast();
  final _boxUnregisteredController = StreamController<String>.broadcast();
  final _boxEventController = StreamController<BoxEventPayload>.broadcast();
  final Future<List<InspectorFrame>> Function(String name)? _onGetBoxFrames;

  _FakeConnectClient({
    Future<List<InspectorFrame>> Function(String name)? onGetBoxFrames,
  }) : _onGetBoxFrames = onGetBoxFrames;

  void emitBoxRegistered(String name) => _boxRegisteredController.add(name);
  void emitBoxUnregistered(String name) => _boxUnregisteredController.add(name);
  void emitBoxEvent(BoxEventPayload payload) =>
      _boxEventController.add(payload);

  @override
  Stream<String> get boxRegistered => _boxRegisteredController.stream;

  @override
  Stream<String> get boxUnregistered => _boxUnregisteredController.stream;

  @override
  Stream<BoxEventPayload> get boxEvent => _boxEventController.stream;

  @override
  Future<List<InspectorFrame>> getBoxFrames(String name) async {
    final handler = _onGetBoxFrames;
    if (handler == null) return const [];
    return await handler(name);
  }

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
