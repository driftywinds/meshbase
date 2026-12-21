import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/contact_directory.dart';
import 'package:meshbase/core/directory_actions.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

class _Radio extends RadioController {
  _Radio(super.model, {super.store});
  bool confirm = true;
  int writes = 0;
  @override
  Future<void> removeContact(List<int> pubkey) async {
    writes++;
    if (confirm)
      model.removeContact(model.contactByPublicKey(hexOf(pubkey))!.id);
  }

  @override
  Future<void> addUpdateContact(Contact contact) async {
    writes++;
    expect(contact.flags, 0);
    expect(contact.outPathLen, 0xff);
    if (confirm)
      model.putContact(
        ContactView(
          id: 'new',
          name: contact.name,
          type: ContactType.chat,
          publicKeyHex: hexOf(contact.pubkey),
        ),
      );
  }
}

void main() {
  sqfliteFfiInit();
  late _Radio radio;
  late DirectoryActions ops;
  setUp(() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppStore.createSchema(db);
    radio = _Radio(testModel(), store: AppStore(db));
    ops = DirectoryActions(radio);
  });
  tearDown(() async => radio.store!.close());
  test(
    'favourites and expired confirmations never write to the radio',
    () async {
      await expectLater(
        ops.archive(DirectoryEntry(radio.model.contacts[1])),
        throwsStateError,
      );
      radio.model.setLinkGeneration(ops.generation + 1);
      await expectLater(
        ops.archive(DirectoryEntry(radio.model.contacts.first)),
        throwsStateError,
      );
      expect(radio.writes, 0);
    },
  );
  test('archive preserves aliases and notes, restore checks read-back and resets permissions', () async {
    final c = radio.model.contacts.first;
    await radio.setContactLocalName(c.id, 'Local');
    await ops.archive(DirectoryEntry(c, note: 'Hill'));
    final archived = (await ops.directory.load(ops.owner)).values.single;
    expect(archived.note, 'Hill');
    expect(archived.snapshot.localName, 'Local');
    radio.confirm = false;
    await expectLater(ops.restore(archived), throwsStateError);
    radio.confirm = true;
    await ops.restore(archived);
    expect(radio.model.contactByPublicKey(c.publicKeyHex)!.localName, 'Local');
    expect(
      (await ops.directory.load(ops.owner)).values.single.archived,
      isFalse,
    );
  });
  test(
    'radio retaining contact fails the removal and keeps the snapshot',
    () async {
      radio.confirm = false;
      await expectLater(
        ops.archive(DirectoryEntry(radio.model.contacts.first)),
        throwsStateError,
      );
      expect(await ops.directory.load(ops.owner), hasLength(1));
    },
  );
}
