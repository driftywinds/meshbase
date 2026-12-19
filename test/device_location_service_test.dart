import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:meshbase/core/location/device_location.dart';

/// Records every call the geolocator seam receives so ordering is observable.
class _RecordingCalls {
  final List<String> log = <String>[];
  LocationPermission checkResult = LocationPermission.whileInUse;
  LocationPermission requestResult = LocationPermission.whileInUse;
  bool servicesEnabled = true;
  LocationSettings? positionSettings;
  DeviceLocationFix fix = const DeviceLocationFix(1.5, 2.5);

  GeolocatorLocationCalls build() => GeolocatorLocationCalls(
    checkPermission: () async {
      log.add('checkPermission');
      return checkResult;
    },
    requestPermission: () async {
      log.add('requestPermission');
      return requestResult;
    },
    isLocationServiceEnabled: () async {
      log.add('isLocationServiceEnabled');
      return servicesEnabled;
    },
    currentPosition: (LocationSettings settings) async {
      log.add('currentPosition');
      positionSettings = settings;
      return fix;
    },
    openAppSettings: () async {
      log.add('openAppSettings');
      return true;
    },
    openLocationSettings: () async {
      log.add('openLocationSettings');
      return true;
    },
  );
}

void main() {
  test(
    'denied permission is requested before location services are checked',
    () async {
      final calls = _RecordingCalls()
        ..checkResult = LocationPermission.denied
        ..requestResult = LocationPermission.denied
        ..servicesEnabled = false;
      final service = GeolocatorDeviceLocationService(calls: calls.build());

      final result = await service.current();

      expect(result, isA<DeviceLocationPermissionDenied>());
      expect((result as DeviceLocationPermissionDenied).permanently, isFalse);
      expect(calls.log, <String>['checkPermission', 'requestPermission']);
    },
  );

  test(
    'granted permission with services off returns ServiceDisabled',
    () async {
      final calls = _RecordingCalls()
        ..checkResult = LocationPermission.whileInUse
        ..servicesEnabled = false;
      final service = GeolocatorDeviceLocationService(calls: calls.build());

      final result = await service.current();

      expect(result, isA<DeviceLocationServiceDisabled>());
      expect(calls.log, <String>[
        'checkPermission',
        'isLocationServiceEnabled',
      ]);
    },
  );

  test('requested permission denied still maps to PermissionDenied', () async {
    final calls = _RecordingCalls()
      ..checkResult = LocationPermission.denied
      ..requestResult = LocationPermission.denied
      ..servicesEnabled = true;
    final service = GeolocatorDeviceLocationService(calls: calls.build());

    final result = await service.current();

    expect(result, isA<DeviceLocationPermissionDenied>());
    expect((result as DeviceLocationPermissionDenied).permanently, isFalse);
    expect(calls.log, <String>['checkPermission', 'requestPermission']);
  });

  test(
    'deniedForever maps to permanently denied without checking services',
    () async {
      final calls = _RecordingCalls()
        ..checkResult = LocationPermission.deniedForever
        ..servicesEnabled = false;
      final service = GeolocatorDeviceLocationService(calls: calls.build());

      final result = await service.current();

      expect(result, isA<DeviceLocationPermissionDenied>());
      expect((result as DeviceLocationPermissionDenied).permanently, isTrue);
      expect(calls.log, <String>['checkPermission']);
    },
  );

  test(
    'request returning deniedForever maps to permanent and skips services',
    () async {
      final calls = _RecordingCalls()
        ..checkResult = LocationPermission.denied
        ..requestResult = LocationPermission.deniedForever
        ..servicesEnabled = false;
      final service = GeolocatorDeviceLocationService(calls: calls.build());

      final result = await service.current();

      expect(result, isA<DeviceLocationPermissionDenied>());
      expect((result as DeviceLocationPermissionDenied).permanently, isTrue);
      expect(calls.log, <String>['checkPermission', 'requestPermission']);
    },
  );

  test('granted prompt, services on and a fix returns the position', () async {
    final calls = _RecordingCalls()
      ..checkResult = LocationPermission.denied
      ..requestResult = LocationPermission.whileInUse
      ..servicesEnabled = true
      ..fix = const DeviceLocationFix(48.85837, 2.29448);
    final service = GeolocatorDeviceLocationService(
      timeLimit: const Duration(seconds: 7),
      calls: calls.build(),
    );

    final result = await service.current();

    expect(result, isA<DeviceLocationFix>());
    expect((result as DeviceLocationFix).lat, 48.85837);
    expect(result.lon, 2.29448);
    expect(calls.log, <String>[
      'checkPermission',
      'requestPermission',
      'isLocationServiceEnabled',
      'currentPosition',
    ]);
    expect(calls.positionSettings!.accuracy, LocationAccuracy.high);
    expect(calls.positionSettings!.timeLimit, const Duration(seconds: 7));
  });

  test('settings hooks delegate to the geolocator calls', () async {
    final calls = _RecordingCalls();
    final service = GeolocatorDeviceLocationService(calls: calls.build());

    await service.openAppSettings();
    await service.openLocationSettings();

    expect(calls.log, <String>['openAppSettings', 'openLocationSettings']);
  });
}
