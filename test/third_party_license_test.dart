import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/third_party_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('MeshCore Open MIT notice is bundled', () async {
    final notice = await rootBundle.loadString(
      'third_party/meshcore-open/LICENSE',
    );
    expect(notice, contains('Copyright (c) 2025 zjs81'));
    expect(notice, contains('Permission is hereby granted'));
    expect(notice, contains('THE SOFTWARE IS PROVIDED "AS IS"'));
  });

  test('MeshCore Open notice is registered with LicenseRegistry', () async {
    registerThirdPartyLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    expect(
      entries.any(
        (LicenseEntry entry) =>
            entry.packages.contains('MeshCore Open (map adaptations)'),
      ),
      isTrue,
    );
  });
}
