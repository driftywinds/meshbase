import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Versioned, authenticated local export. Format fixes the algorithms and
/// work factor, so an untrusted header cannot select them.
class BackupFile {
  static const limit = 32 * 1024 * 1024;
  static final _magic = ascii.encode('Meshbase1');
  static const _saltSize = 16;
  static Future<SecretKey> _key(String password, List<int> salt) {
    if (password.length < 12 || password.length > 512)
      throw const FormatException();
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 600000,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  }

  static Future<Uint8List> seal(
    Map<String, Object?> snapshot,
    String password,
  ) => Isolate.run(() async {
    final data = utf8.encode(jsonEncode(snapshot));
    final cipher = AesGcm.with256bits();
    if (data.length +
            _magic.length +
            _saltSize +
            cipher.nonceLength +
            cipher.macAlgorithm.macLength >
        limit)
      throw const FormatException();
    final rng = Random.secure();
    final salt = List<int>.generate(_saltSize, (_) => rng.nextInt(256));
    final box = await cipher.encrypt(
      data,
      secretKey: await _key(password, salt),
      aad: _magic,
    );
    return (BytesBuilder()
          ..add(_magic)
          ..add(salt)
          ..add(box.concatenation()))
        .takeBytes();
  });
  static Future<Map<String, dynamic>> open(Uint8List bytes, String password) =>
      Isolate.run(() async {
        final cipher = AesGcm.with256bits();
        final at = _magic.length + _saltSize;
        if (bytes.length > limit ||
            bytes.length <=
                at + cipher.nonceLength + cipher.macAlgorithm.macLength ||
            !bytes
                .take(_magic.length)
                .toList()
                .asMap()
                .entries
                .every((e) => _magic[e.key] == e.value))
          throw const FormatException();
        final box = SecretBox.fromConcatenation(
          bytes.sublist(at),
          nonceLength: cipher.nonceLength,
          macLength: cipher.macAlgorithm.macLength,
        );
        final data = await cipher.decrypt(
          box,
          secretKey: await _key(password, bytes.sublist(_magic.length, at)),
          aad: _magic,
        );
        return jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
      });
}
