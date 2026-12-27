import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:hive_ce_flutter/src/type_registry_extensions.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:test/test.dart';

final _documentsPath = p.absolute('documents');

class _RecordingWidgetsFlutterBinding extends WidgetsFlutterBinding {
  final observers = <WidgetsBindingObserver>[];

  @override
  void addObserver(WidgetsBindingObserver observer) {
    observers.add(observer);
    super.addObserver(observer);
  }

  void dispatchLifecycleState(AppLifecycleState state) =>
      handleAppLifecycleStateChanged(state);
}

class _FakePathProviderPlatform extends PathProviderPlatform {
  var documentsPathCalls = 0;

  @override
  Future<String?> getApplicationDocumentsPath() async {
    documentsPathCalls++;
    return _documentsPath;
  }
}

void main() {
  late _RecordingWidgetsFlutterBinding binding;
  late _FakePathProviderPlatform pathProvider;

  setUpAll(() {
    binding = _RecordingWidgetsFlutterBinding();
  });

  setUp(() {
    pathProvider = _FakePathProviderPlatform();
    PathProviderPlatform.instance = pathProvider;
  });

  Future<String?> initPath(String? dir) async {
    String? initPath;
    await TypeRegistryImpl().initFlutterCommon(
      dir: dir,
      initHive: (path) => initPath = path,
    );
    return initPath;
  }

  group('TypeRegistryX.initFlutterCommon()', () {
    test('uses the documents directory when dir is null', () async {
      expect(await initPath(null), _documentsPath);
      expect(pathProvider.documentsPathCalls, 1);
    });

    test('resolves a relative dir against the documents directory', () async {
      expect(await initPath('boxes'), p.join(_documentsPath, 'boxes'));
      expect(pathProvider.documentsPathCalls, 1);
    });

    test('uses an absolute dir as-is', () async {
      final dir = p.absolute('boxes');
      expect(await initPath(dir), dir);
      expect(pathProvider.documentsPathCalls, 0);
    });

    test(
      'registers lifecycle observer only once across multiple calls',
      () async {
        await initPath(null);
        await initPath(null);
        await initPath(null);

        expect(binding.observers, hasLength(1));
      },
    );

    test(
      'flushes open boxes on paused, hidden, and detached without errors',
      () async {
        await initPath(null);

        final tempDir = await Directory.systemTemp.createTemp(
          'hive_flutter_flush_test_',
        );
        final box = await Hive.openBox<String>(
          'flush_test',
          path: tempDir.path,
        );
        final flutterErrors = <FlutterErrorDetails>[];
        final previousOnError = FlutterError.onError;
        FlutterError.onError = flutterErrors.add;

        addTearDown(() async {
          FlutterError.onError = previousOnError;
          if (box.isOpen) await box.close();
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });

        await box.put('key', 'value');

        for (final state in const [
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.detached,
        ]) {
          binding.dispatchLifecycleState(state);
        }

        // Allow unawaited flush futures to settle so any unhandled errors surface.
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(flutterErrors, isEmpty);
        expect(box.get('key'), 'value');
      },
    );
  });
}
