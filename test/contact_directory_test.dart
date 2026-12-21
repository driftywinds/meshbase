import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/contact_directory.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  sqfliteFfiInit();
  test('directory separates radios and same-prefix peers, excludes radio access flags', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await AppStore.createSchema(db);
    final directory = AppStore(db).directory;
    final a = 'ab' * 32, b = 'cd' * 32;
    final contact = testModel().contacts[1].copyWith(localName: 'Friend');
    final peer = DirectoryEntry(
      contact,
      note: 'Private',
      labels: 'Hill, Home, Hill',
      archived: true,
    );
    await directory.save(a, peer);
    await directory.save(
      a,
      DirectoryEntry(
        ContactView(
          id: contact.id,
          name: contact.name,
          type: contact.type,
          publicKeyHex: '${contact.publicKeyHex.substring(0, 62)}ff',
        ),
      ),
    );
    expect(await directory.load(b), isEmpty);
    final restored = await ContactDirectory(db).load(a.toUpperCase());
    expect(restored.length, 2);
    final one = restored[contact.publicKeyHex]!;
    expect(one.groups, {'Hill', 'Home'});
    expect(one.snapshot.localName, 'Friend');
    expect(one.note, 'Private');
    expect(one.snapshot.flags, 0);
    expect(one.archived, isTrue);
    await directory.forget(a, contact.publicKeyHex);
    expect(await directory.load(a), hasLength(1));
    await expectLater(directory.load('abcd'), throwsArgumentError);
  });
}
