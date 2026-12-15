import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/contact_qr.dart';

const _key = '9cd8fcf22a47333b591d96a2b848b73f457b1bb1a3ea2453a885f9e5787765b1';

void main() {
  group('MeshCore contact QR URLs', () {
    test('builds the documented URL', () {
      expect(
        buildContactQrUri(name: 'Example Contact', publicKeyHex: _key, type: 1),
        'meshcore://contact/add?name=Example+Contact&public_key=$_key&type=1',
      );
    });

    test('round trips every contact type and unicode names', () {
      for (final type in <int>[1, 2, 3, 4]) {
        for (final name in <String>[
          'drifty',
          'Søren repeater',
          'café sensor',
        ]) {
          final uri = buildContactQrUri(
            name: name,
            publicKeyHex: _key,
            type: type,
          );
          final result = parseContactQr(uri);
          expect(result.isValid, isTrue, reason: uri);
          expect(result.data!.name, name);
          expect(result.data!.publicKeyHex, _key);
          expect(result.data!.type, type);
        }
      }
    });

    test('normalizes an uppercase key and scheme/host', () {
      final result = parseContactQr(
        'MESHCORE://CONTACT/add?name=Bob&public_key=${_key.toUpperCase()}&type=2',
      );
      expect(result.data!.publicKeyHex, _key);
      expect(result.data!.type, 2);
    });

    test('rejects channel QR codes with a specific failure', () {
      final result = parseContactQr(
        'meshcore://channel/add?name=Public&secret='
        '8b3387e9c5cdea6ac9e5edbaa115cd72',
      );
      expect(result.failure, ContactQrFailure.channelNotSupported);
    });

    test('rejects non-contact and malformed values', () {
      expect(
        parseContactQr('https://example.com').failure,
        ContactQrFailure.notContact,
      );
      expect(
        parseContactQr('meshcore://contact/add?name=Bob&type=1').failure,
        ContactQrFailure.missingField,
      );
      expect(
        parseContactQr(
          'meshcore://contact/add?name=${'a' * 32}&public_key=$_key&type=1',
        ).failure,
        ContactQrFailure.nameTooLong,
      );
      expect(
        parseContactQr('meshcore://contact/add?name=Bob&public_key=abcd&type=1')
            .failure,
        ContactQrFailure.invalidPublicKey,
      );
      expect(
        parseContactQr(
          'meshcore://contact/add?name=Bob&public_key=$_key&type=9',
        ).failure,
        ContactQrFailure.invalidType,
      );
    });

    test('refuses to build an unusable contact URL', () {
      expect(
        () => buildContactQrUri(name: '', publicKeyHex: _key, type: 1),
        throwsArgumentError,
      );
      expect(
        () => buildContactQrUri(name: 'a' * 32, publicKeyHex: _key, type: 1),
        throwsArgumentError,
      );
      expect(
        () => buildContactQrUri(name: 'Bob', publicKeyHex: 'not-hex', type: 1),
        throwsArgumentError,
      );
      expect(
        () => buildContactQrUri(name: 'Bob', publicKeyHex: _key, type: 0),
        throwsArgumentError,
      );
    });
  });
}
