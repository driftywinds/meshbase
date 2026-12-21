import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release runs Android lint with List.removeLast support', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(release,contains("java-version: '21'"));
  });

  test('single and combined APK builds use Flutter platform names', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    // Flutter 3.50.3, flutter build apk -h -v, --target-platform.
    for (final entry in const {
      'arm64-v8a': 'android-arm64',
      'armeabi-v7a': 'android-arm',
      'x86_64': 'android-x64',
    }.entries) {
      expect(release, contains('${entry.value}:${entry.key}'));
      expect(
        release,
        matches(
          RegExp(
            '${RegExp.escape(entry.key)}[)]\\s+build --target-platform ${entry.value}\\s',
          ),
        ),
      );
    }
  });

  test('release signing is limited to main or a version tag', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(
      release,
      contains(
        "if: github.ref == 'refs/heads/main' || "
        "startsWith(github.ref, 'refs/tags/v')",
      ),
    );
    expect(release, contains('environment: release'));
  });
}
