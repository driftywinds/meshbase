import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no application data may enter an Android backup or transfer', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="false"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );

    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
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

  test('phone location is foreground-only and declared exactly once', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');
    expect(manifest, contains('android.permission.INTERNET'));
    expect(
      RegExp('android.permission.ACCESS_FINE_LOCATION').allMatches(manifest),
      hasLength(1),
      reason: 'Neither a duplicate nor a maxSdkVersion cap may hide it.',
    );
    expect(
      RegExp('android.permission.ACCESS_COARSE_LOCATION').allMatches(manifest),
      hasLength(1),
    );
    expect(
      manifest,
      contains(
        '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />',
      ),
    );
    expect(
      manifest,
      contains(
        '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />',
      ),
    );
    expect(
      manifest,
      isNot(contains('android.permission.ACCESS_BACKGROUND_LOCATION')),
    );
  });
}
