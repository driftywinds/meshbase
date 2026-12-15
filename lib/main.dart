import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppStore? store;
  try {
    store = await AppStore.open();
  } on Object catch (error) {
    // If the database cannot open, the app still runs with an in-memory model.
    debugPrint('Meshbase: could not open the history store: $error');
    store = null;
  }
  runApp(MeshbaseApp(store: store));
}
