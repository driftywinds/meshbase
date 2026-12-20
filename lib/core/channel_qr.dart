import 'dart:convert';

/// meshcore-dev/MeshCore companion-v1.19.0 docs/qr_codes.md. Region scope
/// is optional metadata, outside the firmware's SET_CHANNEL payload.
final class ChannelQr {
  const ChannelQr._(this.name, this.secretHex, this.regionScope);

  final String name;
  final String secretHex;
  final String? regionScope;

  static ChannelQr? parse(String raw) {
    try {
      final uri = Uri.tryParse(raw.trim());
      if (uri == null ||
          uri.scheme != 'meshcore' ||
          uri.host != 'channel' ||
          uri.path != '/add' ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.hasFragment)
        return null;
      final fields = uri.queryParametersAll;
      if (fields.values.any((values) => values.length != 1)) return null;
      final name = fields['name']?.single;
      final secret = fields['secret']?.single;
      final region = fields['region_scope']?.single;
      if (name == null || secret == null) return null;
      return fromFields(name, secret, regionScope: region);
    } on FormatException {
      return null;
    }
  }

  static ChannelQr? fromFields(
    String name,
    String secret, {
    String? regionScope,
  }) {
    final controls = RegExp(r'[\x00-\x1f\x7f]');
    if (name.trim().isEmpty ||
        utf8.encode(name).length > 32 ||
        controls.hasMatch(name) ||
        controls.hasMatch(regionScope ?? '') ||
        !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(secret) ||
        secret == '0' * 32)
      return null;
    return ChannelQr._(name, secret.toLowerCase(), regionScope);
  }

  String encode() => Uri(
    scheme: 'meshcore',
    host: 'channel',
    path: '/add',
    queryParameters: {
      'name': name,
      'secret': secretHex,
      'region_scope': ?regionScope,
    },
  ).toString();
}
