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

  // Chat thread
  static String threadEmpty(String title) => 'No messages in $title';
  static String messagePlaceholder(String title) => 'Message $title...';
  static const channelWarning = 'Names in channels are claimed, not verified.';
  static const sendTooltip = 'Send';
  static const retryTooltip = 'Not sent. Tap to retry.';
  static const radioDisconnectedBar =
      'Radio not connected; messages will queue.';
  static const catchingUp = 'Catching up…';
  static const participantsTooltip = 'Participants';
  static const moreTooltip = 'More';

  // Thread overflow menus (see docs/chat-thread.md)
  static const channelInfo = 'Channel info';
  static const pathHashSize = 'Path hash size';
  static const regionScope = 'Region scope';
  static const shareMyContact = 'Share my LoRa contact';
  static const signedMessages = 'Signed messages';
  static const clearAllMessages = 'Clear all messages';
  static const requestTelemetry = 'Request telemetry';
  static const setPath = 'Set path';
  static const resetOutgoingPath = 'Reset outgoing path';
  static const fixFloodMode = 'Fix flood mode';

  static String bytesLeft(int left) => '$left bytes left';
  static const messageTooLong = 'Message is longer than 160 bytes';

  // Delivery states, direct messages only.
  static const statusQueued = 'Queued';
  static const statusSent = 'Sent';
  static const statusAcknowledged = 'Acknowledged';
  static const statusFailed = 'Not sent';
}
