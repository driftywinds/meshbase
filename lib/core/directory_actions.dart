import 'app_model.dart';
import 'contact_directory.dart';
import 'radio/radio_controller.dart';
import 'strings.dart';

/// A confirmation applies to one link generation only. Stop a batch at
/// the first failed read-back so remaining contacts are never silently lost.
class DirectoryActions {
  DirectoryActions(this.radio)
    : owner = radio.model.device!.publicKeyHex,
      generation = radio.model.linkGeneration;
  final RadioController radio;
  final String owner;
  final int generation;
  ContactDirectory get directory => radio.store!.directory;
  AppModel get model => radio.model;
  void check() {
    if (model.connection != RadioConnection.connected ||
        owner != model.device?.publicKeyHex ||
        generation != model.linkGeneration) {
      throw StateError(strings.directoryActionsConnectionChanged);
    }
  }

  Future<void> archive(DirectoryEntry item) async {
    check();
    final key = item.snapshot.publicKeyHex;
    final current = model.contactByPublicKey(key);
    if (current == null ||
        current.favourite ||
        current.type == ContactType.unknown)
      throw StateError(strings.directoryActionsContactChanged);
    await directory.save(owner, item.update(current, archived: true));
    check();
    final latest = model.contactByPublicKey(key);
    if (latest == null ||
        latest.favourite ||
        latest.name != current.name ||
        latest.localName != current.localName)
      throw StateError(strings.directoryActionsContactChanged);
    await radio.removeContact(bytesFromHex(key));
    check();
    if (model.contactByPublicKey(key) != null)
      throw StateError(strings.directoryActionsRemovalUnconfirmed);
  }

  Future<void> restore(DirectoryEntry item) async {
    check();
    final c = item.snapshot;
    final device = model.device!;
    if (device.contactCap <= model.contacts.length ||
        c.type == ContactType.unknown ||
        model.contactByPublicKey(c.publicKeyHex) != null ||
        model.contacts.any((v) => v.publicKeyPrefix == c.publicKeyPrefix))
      throw StateError(strings.directoryActionsNoEligibleSlot);
    // Never restore stale permission flags or routes.
    await radio.addUpdateContact(
      radio.contactFrameFor(c, flags: 0, outPathLen: 0xff, outPathHex: ''),
    );
    check();
    final added = model.contactByPublicKey(c.publicKeyHex);
    if (added == null)
      throw StateError(strings.directoryActionsRestoreUnconfirmed);
    if (c.localName.isNotEmpty)
      await radio.setContactLocalName(added.id, c.localName);
    check();
    await directory.save(owner, item.update(c, archived: false));
  }
}
