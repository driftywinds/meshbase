import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/radio/ble_transport.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  const link = MethodChannel('com.dw.meshbase/link');
  final requested = <int>[];
  var androidSdk = 33;

  setUp(() {
    requested.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(link, (
      MethodCall call,
    ) async {
      if (call.method == 'androidSdk') return androidSdk;
      return null;
    });
    binding.defaultBinaryMessenger.setMockMethodCallHandler(permissions, (
      MethodCall call,
    ) async {
      if (call.method != 'requestPermissions') return null;
      final ids = (call.arguments as List<Object?>).cast<int>();
      requested.addAll(ids);
      return <int, int>{
        for (final id in ids)
          id: id == Permission.locationWhenInUse.value ? 1 : 0,
      };
    });
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(permissions, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(link, null);
  });

  test(
    'Android 12+ reports a denied Bluetooth grant without asking location',
    () async {
      androidSdk = 33;
      expect(await BleRadioScanner().requestPermissions(), isFalse);
      expect(requested, isNot(contains(Permission.locationWhenInUse.value)));
    },
  );

  test(
    'older Android still uses location when Bluetooth permissions are absent',
    () async {
      androidSdk = 29;
      expect(await BleRadioScanner().requestPermissions(), isTrue);
      expect(requested, contains(Permission.locationWhenInUse.value));
    },
  );
}
