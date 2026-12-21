import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const mainDir = 'android/app/src/main';
void main() {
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
