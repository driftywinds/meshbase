import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/location/device_location.dart';
import '../../core/strings.dart';

/// Shows the one SnackBar the app uses for a failed phone-location request.
///
/// Both the Radio settings picker and the Map tab call this so the wording,
/// the Settings actions and the service's settings hooks stay identical. A
/// [DeviceLocationFix] is not an error and shows nothing.
void showDeviceLocationFailure(
  BuildContext context,
  DeviceLocationResult result,
  DeviceLocationService service,
) {
  final String message;
  Future<bool> Function()? settings;
  switch (result) {
    case DeviceLocationFix():
      return;
    case DeviceLocationPermissionDenied(:final permanently):
      message = strings.locationPermissionDenied;
      if (permanently) settings = service.openAppSettings;
    case DeviceLocationServiceDisabled():
      message = strings.locationServicesDisabled;
      settings = service.openLocationSettings;
    case DeviceLocationUnavailable():
      message = strings.locationUnavailable;
  }
  final openSettings = settings;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      action: openSettings == null
          ? null
          : SnackBarAction(
              label: strings.locationSettingsAction,
              onPressed: () {
                unawaited(openSettings());
              },
            ),
    ),
  );
}
