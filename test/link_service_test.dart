import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/link_service.dart';
import 'package:meshbase/core/radio/radio_controller.dart';

import 'radio_controller_test.dart' show scriptedTransport;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('start and stop go over the link service channel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(linkServiceChannel, (MethodCall call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(linkServiceChannel, null),
    );

    await LinkService.start('Heltec V3');
    await LinkService.stop();

    expect(calls.map((MethodCall c) => c.method).toList(), <String>[
      'start',
      'stop',
    ]);
    expect(
      (calls.first.arguments as Map<Object?, Object?>)['name'],
      'Heltec V3',
    );
  });

  test('the keepalive notification names the node, not the board', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(linkServiceChannel, (MethodCall call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(linkServiceChannel, null),
    );

    final controller = RadioController(AppModel());
    await controller.attach(scriptedTransport());
    await Future<void>.delayed(Duration.zero);

    final start = calls.lastWhere((MethodCall c) => c.method == 'start');
    expect((start.arguments as Map<Object?, Object?>)['name'], 'drifty');
    await controller.disconnect();
  });

  test('a lost link updates the notification to reconnecting', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(linkServiceChannel, (MethodCall call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(linkServiceChannel, null),
    );

    final controller = RadioController(
      AppModel(),
      reconnect: (String id) async => throw StateError('offline'),
      reconnectDelay: (int attempt) => const Duration(hours: 1),
    );
    await controller.rememberRadio(id: 'AA:BB', name: 'radio');
    final transport = scriptedTransport();
    await controller.attach(transport);
    await transport.close();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    final start = calls.lastWhere((MethodCall c) => c.method == 'start');
    expect(
      (start.arguments as Map<Object?, Object?>)['status'],
      'Reconnecting to drifty…',
    );
    await controller.disconnect();
  });
}
