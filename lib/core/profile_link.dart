import 'dart:convert';

import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'tuning_profile.dart';

/// Meshbase application link. No radio identity, channel credentials,
/// location or contact data is serialized.
class ProfileLink {
  const ProfileLink(this.name, this.profile);
  static const prefix = 'meshbase://profile/v1/';
  final String name;
  final TuningProfile profile;

  static bool validName(String value) =>
      value.trim().isNotEmpty &&
      value.length <= 60 &&
      !RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]')
          .hasMatch(value);

  String get encoded {
    final p = profile;
    if (!validName(name)) throw const FormatException();
    // Reuse firmware validation. Building this frame performs no I/O.
    Commands.setRadioParams(
      freqKhz: p.freq,
      bandwidthHz: p.bw,
      spreadingFactor: p.sf,
      codingRate: p.cr,
      repeat: p.repeat,
    );
    final data = jsonEncode([name, p.freq, p.bw, p.sf, p.cr, p.repeat]);
    return prefix + base64Url.encode(utf8.encode(data)).replaceAll('=', '');
  }

  static ProfileLink? parse(String input) {
    final link = input.trim();
    if (link.length > 1024 || !link.startsWith(prefix)) return null;
    final payload = link.substring(prefix.length);
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(payload)) return null;
    try {
      final data = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(payload))),
      );
      if (data case [String name, int f, int bw, int sf, int cr, bool repeat]) {
        final result = ProfileLink(name, TuningProfile(f, bw, sf, cr, repeat));
        if (result.encoded == link) return result;
      }
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
    return null;
  }
}
