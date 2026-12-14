/// Every user-facing string lives here, so a second language becomes a data
/// change rather than a hunt through widgets. English only for v1.0.
abstract final class Strings {
  static const appName = 'Meshbase';

  static const tabChats = 'Chats';
  static const tabContacts = 'Contacts';
  static const tabMap = 'Map';
  static const tabSettings = 'Settings';

  static const chatsEmptyTitle = 'No conversations yet';
  static const chatsEmptyBody =
      'Connect a radio to sync channels and messages. History is kept on this '
      'device, because the radio stores none.';

  static const contactsEmptyTitle = 'No contacts yet';
  static const contactsEmptyBody =
      'Contacts appear here when a node is heard or added by its public key.';

  static const settingsEmptyTitle = 'No radio connected';
  static const settingsEmptyBody =
      'Pair a MeshCore radio to configure its frequency, identity and network '
      'settings over Bluetooth.';

  static const mapPlaceholderTitle = 'The map is coming';
  static const mapPlaceholderBody =
      'Meshbase v1.0 ships Chats, Contacts and Settings. The map arrives in a '
      'later release.';

  static const comingSoon = 'Coming soon';
}
