import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Per-node admin passwords the user chose to remember.
///
/// Only a successful admin login writes here; passwords are keyed by the full
/// 32-byte public key so two nodes can never collide. The default
/// implementation goes through the Android Keystore-backed
/// `flutter_secure_storage`; tests inject an in-memory implementation.
abstract interface class AdminPasswordStore {
  Future<String?> read(String publicKeyHex);
  Future<void> write(String publicKeyHex, String password);
  Future<void> delete(String publicKeyHex);
}

final class SecureAdminPasswordStore implements AdminPasswordStore {
  const SecureAdminPasswordStore({this.storage = const FlutterSecureStorage()});

  final FlutterSecureStorage storage;

  static String _key(String publicKeyHex) =>
      'meshbase.admin.password.${publicKeyHex.toLowerCase()}';

  @override
  Future<String?> read(String publicKeyHex) =>
      storage.read(key: _key(publicKeyHex));

  @override
  Future<void> write(String publicKeyHex, String password) =>
      storage.write(key: _key(publicKeyHex), value: password);

  @override
  Future<void> delete(String publicKeyHex) =>
      storage.delete(key: _key(publicKeyHex));
}
