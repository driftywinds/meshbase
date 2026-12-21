import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Duration motionDuration(BuildContext context, Duration normal) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;

Future<void> selectionFeedback(BuildContext context) async {
  if (MediaQuery.disableAnimationsOf(context)) return;
  try {
    await HapticFeedback.selectionClick();
  } on PlatformException {
    return;
  } on MissingPluginException {
    return;
  }
}
