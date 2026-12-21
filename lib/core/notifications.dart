import 'dart:async';

import 'package:flutter/services.dart';

/// Local message notifications, shown by the Android shell.
///
/// One notification per conversation: [show] replaces the notification for
/// that thread and [cancel] removes it when the thread is opened or cleared.
/// Nothing here claims delivery — a notification only means a frame reached
/// the app from the radio.
abstract final class ChatNotifications {
  static const MethodChannel channel = MethodChannel('com.dw.meshbase/notify');

  static final StreamController<String> _taps =
      StreamController<String>.broadcast();
  static bool _handlerInstalled = false;
  static Future<bool> Function(String, String, String)? reply;
  static Future<void> Function()? commandReady;
  static Future<Map<String, String>?> takeCommand() async {
    try {
      return await channel.invokeMapMethod<String, String>('takeCommand');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static bool hidePreviews = false;

  /// Thread keys from notification taps: the app pushes the matching thread.
  static Stream<String> get taps => _taps.stream;

  /// Installs the native-to-Dart tap handler once.
  static void ensureHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'commandReady') {
        await commandReady?.call();
        return null;
      }
      if (call.method == 'reply') {
        final args = call.arguments;
        if (args is! Map ||
            args['threadKey'] is! String ||
            args['identity'] is! String ||
            args['text'] is! String)
          return false;
        return await reply?.call(
              args['threadKey'] as String,
              args['identity'] as String,
              args['text'] as String,
            ) ??
            false;
      }
      if (call.method != 'notificationTap') return null;
      final arguments = call.arguments as Map<Object?, Object?>?;
      final threadKey = arguments?['threadKey'] as String?;
      if (threadKey != null && !_taps.isClosed) _taps.add(threadKey);
      return null;
    });
  }

  static Future<bool> configureSound(String key) async {
    try {
      return await channel.invokeMethod<bool>('sound', {'threadKey': key}) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Shows or replaces the notification for [threadKey].
  static Future<void> show({
    required String threadKey,
    required String title,
    required String body,
    String? replyIdentity,
  }) async {
    // The app installs the handler at start-up. Before that (a bare
    // controller, a unit test) there is no messenger to talk to.
    if (!_handlerInstalled) return;
    try {
      await channel.invokeMethod<void>('notify', <String, Object?>{
        'threadKey': threadKey,
        'title': title,
        'body': body,
        'hidePreviews': hidePreviews,
        if (!hidePreviews && replyIdentity != null)
          'replyIdentity': replyIdentity,
      });
    } on MissingPluginException {
      // Tests, desktop or an install without the native shell.
    } on PlatformException {
      // A platform that cannot notify must not break message handling.
    }
  }

  /// Removes the notification for [threadKey], if there is one.
  static Future<void> cancel(String threadKey) async {
    if (!_handlerInstalled) return;
    try {
      await channel.invokeMethod<void>('cancel', <String, String>{
        'threadKey': threadKey,
      });
    } on MissingPluginException {
      // See [show].
    } on PlatformException {
      // See [show].
    }
  }

  /// The thread a cold-start notification launched the app for, if any.
  static Future<String?> takeLaunchThread() async {
    if (!_handlerInstalled) return null;
    try {
      return await channel.invokeMethod<String>('getLaunchThread');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
