import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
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
