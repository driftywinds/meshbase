import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// The outcome of asking the phone for its own position.
///
/// This is the **phone's** location, never the radio's: the radio keeps its
/// own advertised position, which the app only reads and writes over the
/// companion protocol.
sealed class DeviceLocationResult {
  const DeviceLocationResult();
}

/// The phone reported a position in decimal degrees.
final class DeviceLocationFix extends DeviceLocationResult {
  const DeviceLocationFix(this.lat, this.lon);

  final double lat;
  final double lon;
}

/// The OS did not grant location access. [permanently] means the user must
/// open the app's system settings to grant it again.
final class DeviceLocationPermissionDenied extends DeviceLocationResult {
  const DeviceLocationPermissionDenied({required this.permanently});

  final bool permanently;
}

/// The phone's system location switch is off.
final class DeviceLocationServiceDisabled extends DeviceLocationResult {
  const DeviceLocationServiceDisabled();
}

/// No position could be obtained. [reason] is for diagnostics only; the UI
/// shows one friendly message for every reason.
final class DeviceLocationUnavailable extends DeviceLocationResult {
  const DeviceLocationUnavailable(this.reason);

  final String reason;
}

/// The app's seam for the phone's own location (as opposed to a radio's
/// advertised position). Tests substitute a fake implementation.
abstract interface class DeviceLocationService {
  /// Returns the phone's current position, asking for the permission when the
  /// user initiated this call. Never returns accuracy information: the UI is
  /// not allowed to show a precision the phone did not promise.
  Future<DeviceLocationResult> current();

  /// Opens the app's system settings page. Only useful after the permission
  /// was permanently denied.
  Future<bool> openAppSettings();
}

/// The production implementation, backed by the MIT-licensed `geolocator`
/// package.
class GeolocatorDeviceLocationService implements DeviceLocationService {
  const GeolocatorDeviceLocationService({
    this.timeLimit = const Duration(seconds: 15),
  });

  /// How long a single foreground fix may take before it is reported as
  /// unavailable. A phone without a fix (indoors, no GPS) must not leave the
  /// button spinning forever.
  final Duration timeLimit;

  @override
  Future<DeviceLocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const DeviceLocationServiceDisabled();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // Requesting here is allowed: both callers only reach this method
        // after the user tapped "Use current location" or the map's
        // go-to-my-location button. Opening a screen never asks by itself.
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const DeviceLocationPermissionDenied(permanently: false);
      }
      if (permission == LocationPermission.deniedForever) {
        return const DeviceLocationPermissionDenied(permanently: true);
      }
      if (permission == LocationPermission.unableToDetermine) {
        return const DeviceLocationUnavailable('permission state unknown');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeLimit,
        ),
      );
      return DeviceLocationFix(position.latitude, position.longitude);
    } on LocationServiceDisabledException {
      return const DeviceLocationServiceDisabled();
    } on PermissionDeniedException {
      return const DeviceLocationPermissionDenied(permanently: false);
    } on TimeoutException {
      return const DeviceLocationUnavailable('timed out waiting for a fix');
    } on Object catch (error) {
      return DeviceLocationUnavailable(error.toString());
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}
