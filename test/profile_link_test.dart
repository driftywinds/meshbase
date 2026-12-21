import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/profile_link.dart';
import 'package:meshbase/core/tuning_profile.dart';

void main() {
  const profile = TuningProfile(867200, 62500, 8, 5, false);
  test('tuning only, including unicode and punctuation, round trips', () {
    const share = ProfileLink('Crête / 山 #2', profile);
    final parsed = ProfileLink.parse(share.encoded)!;
    expect(parsed.name, share.name);
    expect(parsed.profile.encoded, profile.encoded);
    expect(parsed.encoded, startsWith('meshbase://profile/v1/'));
  });
  test('rejects malformed, ambiguous and unsupported imports', () {
    final link = const ProfileLink('x', profile).encoded;
    String wrap(List<Object> input) =>
        ProfileLink.prefix +
        base64Url.encode(utf8.encode(jsonEncode(input))).replaceAll('=', '');
    for (final invalid in [
      'x' * 2048,
      'meshbase://profile/v1/xxx',
      '$link?x=1',
      '$link#fragment',
      link.replaceAll('/v1/', '/v2/'),
      link.replaceAll('profile', 'x@profile'),
      wrap(['test', 867200, 62500, 4, 5, false]),
      wrap(['test', 867200, 62500, 8, 5, 1]),
      wrap(['test', 867200, 62500, 8, 5, false, 'extra']),
      wrap(['\u202eabc', 867200, 62500, 8, 5, false]),
      wrap(['a' * 61, 867200, 62500, 8, 5, false]),
    ]) {
      expect(ProfileLink.parse(invalid), isNull, reason: invalid);
    }
  });
}
