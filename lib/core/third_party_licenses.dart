import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registers notices for bundled assets and code, which Flutter's automatic
/// per-package license collection cannot discover.
void registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['JoyPixels'],
      '''
JoyPixels 11.0 © 2026 JoyPixels Inc. Used with permission.
JoyPixels is a trademark of JoyPixels Inc. The font is excluded from
the Meshbase source license. See https://joypixels.com/license
''',
    );
    final notice = await rootBundle.loadString(
      'third_party/meshcore-open/LICENSE',
    );
    yield LicenseEntryWithLineBreaks(const <String>[
      'MeshCore Open (map adaptations)',
    ], notice);
  });
}
