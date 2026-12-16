import 'package:flutter/services.dart';

import '../strings.dart';

/// Android foreground service channel. The native side only keeps the
/// process alive and shows an ongoing notification; the BLE link is Dart.
const MethodChannel linkServiceChannel = MethodChannel('com.dw.meshbase/link');

/// Starts and stops the keepalive service, tolerating platforms without it
/// (tests, desktop, or an install where the channel is absent).
class LinkService {
  static Future<void> start(String radioName, {String? status}) async {
    try {
      await linkServiceChannel.invokeMethod<void>('start', <String, Object?>{
        'name': radioName,
        'status': status ?? Strings.linkStatusConnectedTo(radioName),
      });
    } on Object {
      // No native service here (tests without a binding, desktop, or a
      // platform without the channel). The link still works; only its
      // priority is lost.
    }
  }

  static Future<void> stop() async {
    try {
      await linkServiceChannel.invokeMethod<void>('stop');
    } on Object {
      // Nothing to stop or no native service on this platform.
    }
  }
}
