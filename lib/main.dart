import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/app_store.dart';
import 'core/third_party_licenses.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  } on MissingPluginException {
    // No Android system bars on this host.
  } on PlatformException {
    // Keep the platform defaults if the window cannot change modes.
  }
  registerThirdPartyLicenses();
  AppStore? store;
  try {
    // A store that never opens must not keep the app from starting.
    store = await AppStore.open().timeout(const Duration(seconds: 10));
  } on Object catch (error) {
    // If the database cannot open, the app still runs with an in-memory model.
    debugPrint('Meshbase: could not open the history store: $error');
    store = null;
  }
  runApp(MeshbaseApp(store: store));
}
