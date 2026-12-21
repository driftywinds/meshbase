import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../strings.dart';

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
  const DeviceLocationFix(
    this.lat,
    this.lon, {
    this.accuracyMeters,
    this.timestamp,
  });

  /// Optional horizontal accuracy and time reported by the phone.
  final double? accuracyMeters;
  final DateTime? timestamp;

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
  /// user initiated this call. Only display accuracy supplied by the device.
  Future<DeviceLocationResult> current();

  /// Opens the app's system settings page. Only useful after the permission
  /// was permanently denied.
  Future<bool> openAppSettings();

  /// Opens the phone's system location settings page. Used when location
  /// services are switched off.
  Future<bool> openLocationSettings();
}

/// The thin, injectable seam over `geolocator`'s static calls.
///
/// Production uses the defaults. Tests replace individual function fields to
/// prove the permission/service ordering without a platform channel.
class GeolocatorLocationCalls {
  const GeolocatorLocationCalls({
    this.checkPermission = Geolocator.checkPermission,
    this.requestPermission = Geolocator.requestPermission,
    this.isLocationServiceEnabled = Geolocator.isLocationServiceEnabled,
    this.currentPosition = _geolocatorCurrentPosition,
    this.openAppSettings = Geolocator.openAppSettings,
    this.openLocationSettings = Geolocator.openLocationSettings,
  });

  final Future<LocationPermission> Function() checkPermission;
  final Future<LocationPermission> Function() requestPermission;
  final Future<bool> Function() isLocationServiceEnabled;
  final Future<DeviceLocationFix> Function(LocationSettings) currentPosition;
  final Future<bool> Function() openAppSettings;
  final Future<bool> Function() openLocationSettings;
}

Future<DeviceLocationFix> _geolocatorCurrentPosition(
  LocationSettings settings,
) async {
  final position = await Geolocator.getCurrentPosition(
    locationSettings: settings,
  );
  return DeviceLocationFix(
    position.latitude,
    position.longitude,
    accuracyMeters: position.accuracy,
    timestamp: position.timestamp,
  );
}

/// The production implementation, backed by the MIT-licensed `geolocator`
/// package.
class GeolocatorDeviceLocationService implements DeviceLocationService {
  const GeolocatorDeviceLocationService({
    this.timeLimit = const Duration(seconds: 15),
    this.calls = const GeolocatorLocationCalls(),
  });

  /// How long a single foreground fix may take before it is reported as
  /// unavailable. A phone without a fix (indoors, no GPS) must not leave the
  /// button spinning forever.
  final Duration timeLimit;

  /// The `geolocator` calls this service makes. Tests inject a fake seam.
  final GeolocatorLocationCalls calls;

  @override
  Future<DeviceLocationResult> current() async {
    final calls = this.calls;
    try {
      var permission = await calls.checkPermission();
      if (permission == LocationPermission.denied) {
        // Requesting here is allowed: both callers only reach this method
        // after the user tapped "Use current location" or the map's
        // go-to-my-location button. Opening a screen never asks by itself.
        permission = await calls.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const DeviceLocationPermissionDenied(permanently: false);
      }
      if (permission == LocationPermission.deniedForever) {
        return const DeviceLocationPermissionDenied(permanently: true);
      }
      if (permission == LocationPermission.unableToDetermine) {
        return DeviceLocationUnavailable(
          strings.deviceLocationPermissionStateUnknown,
        );
      }
      // Permission comes first: on first use the OS prompt must still be
      // requested when location services are switched off. Only after access
      // is granted does the service switch become the next blocker.
      if (!await calls.isLocationServiceEnabled()) {
        return const DeviceLocationServiceDisabled();
      }
      return await calls.currentPosition(
        LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeLimit),
      );
    } on LocationServiceDisabledException {
      return const DeviceLocationServiceDisabled();
    } on PermissionDeniedException {
      return const DeviceLocationPermissionDenied(permanently: false);
    } on TimeoutException {
      return DeviceLocationUnavailable(
        strings.deviceLocationTimedOutWaitingForAFix,
      );
    } on Object catch (error) {
      return DeviceLocationUnavailable(error.toString());
    }
  }

  @override
  Future<bool> openAppSettings() => calls.openAppSettings();

  @override
  Future<bool> openLocationSettings() => calls.openLocationSettings();
}
