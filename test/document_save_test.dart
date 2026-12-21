import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/document_save.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.dw.meshbase/document');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('picker receives suggested filename, MIME and exact payload', () async {
    final payload = Uint8List.fromList([0, 2, 255]);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'save');
      expect(call.arguments, {
        'name': 'station.csv',
        'mime': 'text/csv',
        'bytes': payload,
      });
      return true;
    });
    expect(await saveDocument('station.csv', payload, 'text/csv'), isTrue);
  });
  test(
    'cancellation is distinct from write errors and unsafe names rejected',
    () async {
      Future<bool> save([String name = 'map.bin']) =>
          saveDocument(name, Uint8List(1), 'application/octet-stream');
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      expect(await save(), isFalse);
      await expectLater(save('../x'), throwsArgumentError);
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'write_failed'),
      );
      await expectLater(save(), throwsA(isA<PlatformException>()));
    },
  );
}
