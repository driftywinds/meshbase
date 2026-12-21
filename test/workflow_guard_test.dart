import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'dev rebuild is restricted to a recent first-parent commit before signing',
    () {
      final release = File('.github/workflows/release.yml').readAsStringSync();
      final guard = release.indexOf('Select a reviewed main revision');
      expect(guard, greaterThan(0));
      expect(guard, lessThan(release.indexOf('Decode the signing keystore')));
      expect(release, contains(r'[[ "$GITHUB_REF" == refs/heads/main ]]'));
      expect(release, contains(r'[[ "$SOURCE" =~ ^[0-9a-f]{40}$ ]]'));
      expect(
        release,
        contains(
          r'git rev-list --first-parent --max-count=50 "$GITHUB_SHA" | grep -Fx "$SOURCE"',
        ),
      );
      expect(
        release,
        contains(r'target_commitish: ${{ inputs.dev_source || github.sha }}'),
      );
    },
  );

  test('release runs Android lint with List.removeLast support', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(release, contains("java-version: '21'"));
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
