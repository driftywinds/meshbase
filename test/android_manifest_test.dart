import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no application data may enter an Android backup or transfer', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="false"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );

    final rules = File(
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ).readAsStringSync();
    const domains = <String>[
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    ];
    final cloud = rules.substring(
      rules.indexOf('<cloud-backup'),
      rules.indexOf('</cloud-backup>'),
    );
    final transfer = rules.substring(
      rules.indexOf('<device-transfer>'),
      rules.indexOf('</device-transfer>'),
    );
    for (final domain in domains) {
      expect(cloud, contains('<exclude domain="$domain" path="." />'));
      expect(transfer, contains('<exclude domain="$domain" path="." />'));
    }
  });
}
