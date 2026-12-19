import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/location/device_location.dart';
import '../../core/strings.dart';

/// Shows the one SnackBar the app uses for a failed phone-location request.
///
/// Both the Radio settings picker and the Map tab call this so the wording,
/// the permanently-denied Settings action and the service's settings hook stay
/// identical. A [DeviceLocationFix] is not an error and shows nothing.
void showDeviceLocationFailure(
  BuildContext context,
  DeviceLocationResult result,
  DeviceLocationService service,
) {
  final String message;
  var offersSettings = false;
  switch (result) {
    case DeviceLocationFix():
      return;
    case DeviceLocationPermissionDenied(:final permanently):
      message = Strings.locationPermissionDenied;
      offersSettings = permanently;
    case DeviceLocationServiceDisabled():
      message = Strings.locationServicesDisabled;
    case DeviceLocationUnavailable():
      message = Strings.locationUnavailable;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      action: offersSettings
          ? SnackBarAction(
              label: Strings.locationSettingsAction,
              onPressed: () {
                unawaited(service.openAppSettings());
              },
            )
          : null,
    ),
  );
}
