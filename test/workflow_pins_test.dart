import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every third-party workflow action is pinned to a commit SHA', () {
    final workflowDir = Directory('.github/workflows');
    final pin = RegExp(r'uses:\s+[^@\s]+@[0-9a-f]{40}(\s+#.*)?$');
    for (final file in workflowDir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.yml') && !file.path.endsWith('.yaml')) continue;
      for (final line in file.readAsLinesSync()) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('uses:')) continue;
        expect(
          trimmed,
          matches(pin),
          reason: '${file.path}: $trimmed must use a 40-character commit SHA',
        );
      }
    }
  });
}
