import 'dart:async';

import 'package:hive_ce/src/binary/raw_object_writer.dart';
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';

List<int> _encodeValue(Object? value) {
  final writer = RawObjectWriter(TypeRegistryImpl());
  writer.write(value);
  return writer.toBytes();
}

void main() {
  group('ConnectClient', () {
    test(
      'getBoxFrames casts untyped maps, decodes values, and catches decode errors',
      () async {
        final vmService = _FakeVmService(
          onCallServiceExtension: (method, {isolateId, args}) async {
            expect(method, ConnectAction.getBoxFrames.method);
            return Response()
              ..json = {
                'result': [
                  Map<Object?, Object?>.from(
                    InspectorFrame(
                      key: 'valueKey',
                      value: _encodeValue('hello'),
                    ).toJson(),
                  ),
                  Map<Object?, Object?>.from(
                    const InspectorFrame(
                      key: 'corruptKey',
                      value: [255],
                    ).toJson(),
                  ),
                ],
              };
          },
        );
        final client = ConnectClient.forTesting(
          vmService,
          'isolate-1',
          const {},
        );
        addTearDown(() async {
          client.dispose();
          await vmService.close();
        });

        final frames = await client.getBoxFrames('testBox');
        expect(frames, hasLength(2));

        expect(frames[0].key, 'valueKey');
        expect(frames[0].value, 'hello');

        expect(frames[1].key, 'corruptKey');
        expect(frames[1].value, isA<String>());
        expect(frames[1].value as String, startsWith('[Decode error:'));
      },
    );

    test(
      'loadValue deduplicates concurrent calls and emits non-lazy boxEvent',
      () async {
        var callCount = 0;
        var completer = Completer<Response>();

        final vmService = _FakeVmService(
          onCallServiceExtension: (method, {isolateId, args}) {
            expect(method, ConnectAction.loadValue.method);
            callCount++;
            return completer.future;
          },
        );
        final client = ConnectClient.forTesting(
          vmService,
          'isolate-1',
          const {},
        );
        addTearDown(() async {
          client.dispose();
          await vmService.close();
        });

        final events = <BoxEventPayload>[];
        final sub = client.boxEvent.listen(events.add);
        addTearDown(sub.cancel);

        const lazyFrame = InspectorFrame(key: 'k1', value: null, lazy: true);

        final first = client.loadValue('myBox', lazyFrame);
        final duplicate = client.loadValue('myBox', lazyFrame);

        expect(callCount, 1);
        completer.complete(
          Response()..json = {'result': _encodeValue('loadedValue')},
        );
        await Future.wait([first, duplicate]);
        await Future<void>.delayed(Duration.zero);

        expect(callCount, 1);
        expect(events, hasLength(1));
        expect(events.single.box, 'myBox');
        expect(events.single.frame.key, 'k1');
        expect(events.single.frame.value, 'loadedValue');
        expect(events.single.frame.lazy, isFalse);

        // Once the in-flight call finishes, subsequent loads are allowed again
        completer = Completer<Response>()
          ..complete(Response()..json = {'result': _encodeValue('reloaded')});
        await client.loadValue('myBox', lazyFrame);
        expect(callCount, 2);
      },
    );

    test(
      'dispose cancels extension event subscription and closes streams',
      () async {
        final vmService = _FakeVmService();
        addTearDown(vmService.close);

        final client = ConnectClient.forTesting(
          vmService,
          'isolate-1',
          const {},
        );
        expect(vmService.hasExtensionEventListener, isTrue);

        var registeredDone = false;
        var unregisteredDone = false;
        var eventDone = false;

        client.boxRegistered.listen(null, onDone: () => registeredDone = true);
        client.boxUnregistered.listen(
          null,
          onDone: () => unregisteredDone = true,
        );
        client.boxEvent.listen(null, onDone: () => eventDone = true);

        client.dispose();
        await Future<void>.delayed(Duration.zero);

        expect(vmService.hasExtensionEventListener, isFalse);
        expect(registeredDone, isTrue);
        expect(unregisteredDone, isTrue);
        expect(eventDone, isTrue);
      },
    );

    test('mergeSchemas deduplicates by typeId with app schema precedence', () {
      const baseType = HiveSchemaType(typeId: 0, nextIndex: 0, fields: {});
      const otherOverride = HiveSchemaType(typeId: 0, nextIndex: 1, fields: {});
      const otherOnly = HiveSchemaType(typeId: 1, nextIndex: 0, fields: {});
      const appOverride = HiveSchemaType(typeId: 1, nextIndex: 2, fields: {});
      const appOnly = HiveSchemaType(typeId: 2, nextIndex: 0, fields: {});

      final merged = ConnectClient.mergeSchemas(
        base: const {'BaseType': baseType},
        otherSchemas: const [
          HiveSchema(
            nextTypeId: 2,
            types: {'OtherOverride': otherOverride, 'OtherOnly': otherOnly},
          ),
        ],
        appSchemas: const [
          HiveSchema(
            nextTypeId: 3,
            types: {'AppOverride': appOverride, 'AppOnly': appOnly},
          ),
        ],
      );

      expect(
        merged.keys,
        unorderedEquals(['OtherOverride', 'AppOverride', 'AppOnly']),
      );
      expect(merged['OtherOverride'], otherOverride);
      expect(merged['AppOverride'], appOverride);
      expect(merged['AppOnly'], appOnly);
    });
  });
}

class _FakeVmService implements VmService {
  final _extensionEvents = StreamController<Event>.broadcast();
  final Future<Response> Function(
    String method, {
    String? isolateId,
    Map<String, dynamic>? args,
  })?
  _onCallServiceExtension;

  _FakeVmService({
    Future<Response> Function(
      String method, {
      String? isolateId,
      Map<String, dynamic>? args,
    })?
    onCallServiceExtension,
  }) : _onCallServiceExtension = onCallServiceExtension;

  bool get hasExtensionEventListener => _extensionEvents.hasListener;

  Future<void> close() => _extensionEvents.close();

  @override
  Stream<Event> get onExtensionEvent => _extensionEvents.stream;

  @override
  Future<Response> callServiceExtension(
    String method, {
    String? isolateId,
    Map<String, dynamic>? args,
  }) async {
    final handler = _onCallServiceExtension;
    if (handler == null) {
      throw UnimplementedError('Unexpected callServiceExtension: $method');
    }
    return await handler(method, isolateId: isolateId, args: args);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
