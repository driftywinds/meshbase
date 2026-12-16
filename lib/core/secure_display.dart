import 'package:flutter/services.dart';

/// Screenshot protection and device-credential checks for secrets.
///
/// `protect` sets Android's FLAG_SECURE while a key is on screen (no
/// screenshots, no recents thumbnail); `authenticate` asks for the phone's
/// screen lock through the system credential dialog.
abstract final class SecureDisplay {
  static const MethodChannel channel = MethodChannel('com.dw.meshbase/secure');

  static Future<void> protect() async {
    try {
      await channel.invokeMethod<void>('protect');
    } on Object {
      // A test or non-Android host has no secure window.
    }
  }

  static Future<void> unprotect() async {
    try {
      await channel.invokeMethod<void>('unprotect');
    } on Object {
      // See [protect].
    }
  }

  static Future<bool> authenticate(String reason) async {
    try {
      return await channel.invokeMethod<bool>('authenticate', <String, String>{
            'reason': reason,
          }) ??
          false;
    } on Object {
      // Never reveal a secret when the lock cannot be confirmed.
      return false;
    }
  }
}
