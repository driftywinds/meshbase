import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const mainDir = 'android/app/src/main';
void main() {
  test(
    'profile links enter the same import preview at startup and while running',
    () {
      final xml = File('$mainDir/AndroidManifest.xml').readAsStringSync();
      final activity = File('$mainDir/kotlin/com/dw/meshbase/MainActivity.kt')
          .readAsStringSync();
      final app = File('lib/app/app.dart').readAsStringSync();
      expect(
        xml,
        contains(
          'android:scheme="meshbase" android:host="profile" android:pathPrefix="/v1/"',
        ),
      );
      expect(
        xml,
        contains(
          'android:name="flutter_deeplinking_enabled" android:value="false"',
        ),
      );
      expect(activity, contains('Intent.ACTION_VIEW ->'));
      expect(activity, contains('mapOf("profile" to link)'));
      expect('captureCommand(intent)'.allMatches(activity).length, 2);
      expect(
        app,
        contains('ProfileImportPage(radio: _controller, link: profile)'),
      );
    },
  );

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
