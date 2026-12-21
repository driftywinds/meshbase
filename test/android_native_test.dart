import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notifications are tagged by thread instead of colliding on an id', () {
    final source = File(
      'android/app/src/main/kotlin/com/dw/meshbase/MessageNotifications.kt',
    ).readAsStringSync();
    expect(source, contains('.notify(threadKey, ID_BASE, notification)'));
    expect(source, contains('.cancel(threadKey, ID_BASE)'));
    expect(source, isNot(contains('idFor(threadKey)')));
    expect(source, contains('setVisibility(Notification.VISIBILITY_PRIVATE)'));
    expect(source, contains('setPublicVersion(publicVersion)'));
    expect(source, contains('R.string.notification_new_message'));
    expect(source, contains('.setContentTitle(publicTitle)'));
    expect(source, contains('R.string.notification_public_body'));
    expect(
      source,
      contains('val publicBuilder = newBuilder(context, channelId)'),
    );
    expect(source, contains('val builder = newBuilder(context, channelId)'));
  });
}
