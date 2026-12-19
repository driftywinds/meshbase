import 'dart:async';

import 'package:meshbase/core/location/device_location.dart';

/// Test double for the phone-location service. No platform channel is used.
///
/// [result] is returned by [current] unless [pending] is set, in which case
/// the call waits for the test to complete that [Completer].
class FakeDeviceLocationService implements DeviceLocationService {
  FakeDeviceLocationService({
    this.result = const DeviceLocationUnavailable('no fix in the fake'),
  });

  DeviceLocationResult result;
  Completer<DeviceLocationResult>? pending;
  int calls = 0;
  int openAppSettingsCalls = 0;
  int openLocationSettingsCalls = 0;

  @override
  Future<DeviceLocationResult> current() {
    calls++;
    return pending?.future ?? Future<DeviceLocationResult>.value(result);
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCalls++;
    return true;
  }
}
