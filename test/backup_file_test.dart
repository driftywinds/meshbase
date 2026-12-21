import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/backup_file.dart';

void main() {
  test(
    'encrypted export survives a round trip and detects damaged content',
    () async {
      const password = 'test only passphrase';
      const data = {'test': 'message text 👋'};
      final file = await BackupFile.seal(data, password);
      expect(
        utf8.decode(file, allowMalformed: true),
        isNot(contains('message text')),
      );
      expect(await BackupFile.open(file, password), data);
      file.last ^= 1;
      await expectLater(BackupFile.open(file, password), throwsA(anything));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test('reject invalid format and short export passphrases', () async {
    await expectLater(
      BackupFile.open(Uint8List(8), 'pass'),
      throwsFormatException,
    );
    await expectLater(BackupFile.seal({}, 'short'), throwsFormatException);
  });
}
