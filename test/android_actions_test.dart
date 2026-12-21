import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const mainDir = 'android/app/src/main';
void main() {
  test(
    'connection tile requires the system binding permission and opens controls',
    () {
      final xml = File('$mainDir/AndroidManifest.xml').readAsStringSync();
      final tile = File('$mainDir/kotlin/com/dw/meshbase/ConnectionTile.kt')
          .readAsStringSync();
      expect(xml, contains('android.permission.BIND_QUICK_SETTINGS_TILE'));
      expect(tile, contains('action = "com.dw.meshbase.connect"'));
      expect(tile, contains('PendingIntent.FLAG_IMMUTABLE'));
    },
  );
  test('all launcher actions have a native and Flutter navigation target', () {
    final xml = File('$mainDir/res/xml/shortcuts.xml').readAsStringSync();
    final activity = File('$mainDir/kotlin/com/dw/meshbase/MainActivity.kt')
        .readAsStringSync();
    final app = File('lib/app/app.dart').readAsStringSync();
    for (final page in ['connect', 'search', 'outbox']) {
      expect(xml, contains('android:action="com.dw.meshbase.$page"'));
      expect(activity, contains('mapOf("page" to "$page")'));
      expect(app, contains("command['page'] == '$page'"));
    }
  });
}
