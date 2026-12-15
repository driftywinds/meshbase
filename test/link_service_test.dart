import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/radio/link_service.dart';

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
}
