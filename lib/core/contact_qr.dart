import 'dart:convert';

/// Why a scanned QR code could not become a contact.
enum ContactQrFailure {
  notContact,
  channelNotSupported,
  missingField,
  nameTooLong,
  invalidPublicKey,
  invalidType,
}

/// A contact carried by a `meshcore://contact/add?…` QR code.
///
/// Format source: upstream `docs/qr_codes.md` and `docs/faq.md` 7.5:
/// `meshcore://contact/add?name=<url-encoded>&public_key=<64 hex>&type=<1..4>`.
final class ContactQrData {
  const ContactQrData({
    required this.name,
    required this.publicKeyHex,
    required this.type,
  });

  final String name;

  /// Lower-case 64-character hex string.
  final String publicKeyHex;

  /// Firmware contact type byte: 1 chat, 2 repeater, 3 room, 4 sensor.
  final int type;
}

final class ContactQrResult {
  const ContactQrResult._({this.data, this.failure});

  const ContactQrResult.valid(ContactQrData data) : this._(data: data);

  const ContactQrResult.invalid(ContactQrFailure failure)
    : this._(failure: failure);

  final ContactQrData? data;
  final ContactQrFailure? failure;

  bool get isValid => data != null;
}

final RegExp _publicKey = RegExp('^[0-9a-f]{64}\$');

/// Builds the documented MeshCore contact QR URL.
///
/// The radio's contact-name field is 32 bytes including the NUL, so a name
/// longer than 31 UTF-8 bytes is refused here rather than silently cut by the
/// firmware later.
String buildContactQrUri({
  required String name,
  required String publicKeyHex,
  required int type,
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || utf8.encode(trimmed).length > 31) {
    throw ArgumentError.value(name, 'name', 'must be 1..31 UTF-8 bytes');
  }
  final key = publicKeyHex.trim().toLowerCase();
  if (!_publicKey.hasMatch(key)) {
    throw ArgumentError.value(
      publicKeyHex,
      'publicKeyHex',
      'must be 32 bytes of hex',
    );
  }
  if (type < 1 || type > 4) {
    throw ArgumentError.value(type, 'type', 'must be 1..4');
  }
  return Uri(
    scheme: 'meshcore',
    host: 'contact',
    path: '/add',
    queryParameters: <String, String>{
      'name': trimmed,
      'public_key': key,
      'type': '$type',
    },
  ).toString();
}

/// Parses a scanned QR value. Only the documented contact URL is accepted;
/// channel QR codes are called out separately so the user knows why they were
/// not added.
ContactQrResult parseContactQr(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme.toLowerCase() != 'meshcore') {
    return const ContactQrResult.invalid(ContactQrFailure.notContact);
  }
  if (uri.host.toLowerCase() == 'channel') {
    return const ContactQrResult.invalid(ContactQrFailure.channelNotSupported);
  }
  if (uri.host.toLowerCase() != 'contact' || uri.path != '/add') {
    return const ContactQrResult.invalid(ContactQrFailure.notContact);
  }
  final params = uri.queryParameters;
  final name = (params['name'] ?? '').trim();
  final key = (params['public_key'] ?? '').trim().toLowerCase();
  final typeText = (params['type'] ?? '').trim();
  if (name.isEmpty || key.isEmpty || typeText.isEmpty) {
    return const ContactQrResult.invalid(ContactQrFailure.missingField);
  }
  if (utf8.encode(name).length > 31) {
    return const ContactQrResult.invalid(ContactQrFailure.nameTooLong);
  }
  if (!_publicKey.hasMatch(key)) {
    return const ContactQrResult.invalid(ContactQrFailure.invalidPublicKey);
  }
  final type = int.tryParse(typeText);
  if (type == null || type < 1 || type > 4) {
    return const ContactQrResult.invalid(ContactQrFailure.invalidType);
  }
  return ContactQrResult.valid(
    ContactQrData(name: name, publicKeyHex: key, type: type),
  );
}
