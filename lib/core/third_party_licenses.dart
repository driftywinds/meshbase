import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registers notices for code copied into this app, which Flutter's automatic
/// per-package license collection cannot discover.
void registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(() async* {
    final notice = await rootBundle.loadString(
      'third_party/meshcore-open/LICENSE',
    );
    yield LicenseEntryWithLineBreaks(const <String>[
      'MeshCore Open (map adaptations)',
    ], notice);
  });
}
