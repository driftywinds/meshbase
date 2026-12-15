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

  // Chat list
  static const channelsSection = 'Channels';
  static const directMessagesSection = 'Direct messages';
  static const noMessagesYet = 'No messages yet';
  static const newChatTooltip = 'New chat';
  static const newChatTitle = 'New direct message';
  static const noChatContacts = 'No contacts to message yet.';
  static const you = 'You';

  // Contacts
  static const contactsSearchHint = 'Search contacts';
  static const noContactsMatch = 'No contacts match that search';
  static const contactType = 'Type';
  static const publicKeyLabel = 'Public key';
  static const lastHeardLabel = 'Last heard';
  static const positionLabel = 'Position';
  static const messageAction = 'Message';
  static const resetPathAction = 'Reset path';
  static const removeContactAction = 'Remove contact';
  static const cancelAction = 'Cancel';
  static const removeAction = 'Remove';
  static const removeContactConfirmTitle = 'Remove this contact?';
  static const removeContactConfirmBody =
      'The contact is removed from the radio and this device. Its message '
      'history stays on this device.';
  static const copiedToClipboard = 'Copied';
  static const pathUnknown = 'Path: Flood (unknown)';
  static String contactCount(int count) =>
      count == 1 ? '1 contact' : '$count contacts';

  // Settings
  static const appTab = 'App';
  static const meshCoreTab = 'MeshCore';
  static const sectionDevice = 'Device';
  static const sectionRadio = 'Radio';
  static const sectionBatteryStorage = 'Battery & storage';
  static const sectionNetwork = 'Network';
  static const sectionAppearance = 'Appearance';
  static const sectionAbout = 'About';
  static const themeLabel = 'Theme';
  static const themeDark = 'Dark';
  static const versionLabel = 'Version';
  static const licencesLabel = 'Licences';
  static const firmwareLabel = 'Firmware';
  static const nodeNameLabel = 'Node name';
  static const deviceLabel = 'Device';
  static const connectionLabel = 'Connection';
  static const connected = 'Connected';
  static const disconnected = 'Disconnected';
  static const connecting = 'Connecting';
  static const demoRadioNote =
      'Demo radio — sample data until a MeshCore radio is connected.';
  static const frequencyLabel = 'Frequency';
  static const bandwidthLabel = 'Bandwidth';
  static const spreadingFactorLabel = 'Spreading factor';
  static const codingRateLabel = 'Coding rate';
  static const txPowerLabel = 'TX power';
  static const pathHashModeLabel = 'Path hash mode';
  static const batteryLabel = 'Battery';
  static const storageLabel = 'Storage';
  static const channelSlotsLabel = 'Channel slots';
  static const contactCapLabel = 'Contact cap';
  static const aboutBody =
      'Meshbase is an open-source Android client for MeshCore mesh radios.';

  // Connect
  static const connectRadio = 'Connect radio';
  static const connectRadioBody =
      'Pair a MeshCore companion radio over Bluetooth. The demo data stays '
      'visible until a radio is connected.';
  static const scanForRadios = 'Scan for radios';
  static const scanningForRadios = 'Scanning…';
  static const noRadiosFound =
      'No MeshCore radios found. Check the radio runs BLE companion firmware '
      'and is close to the phone (the Heltec V3 Bluetooth range is short).';
  static const bluetoothPermissionDenied =
      'Bluetooth permission is needed to scan for radios.';
  static String connectingTo(String name) => 'Connecting to $name…';
  static const pairingHint =
      'If your phone asks to pair, enter the radio\'s PIN. The default is '
      '123456; a radio with a screen shows its own code.';
  static const connectFailed = 'Could not connect';
  static const disconnectAction = 'Disconnect';
  static const disconnectConfirmTitle = 'Disconnect from radio?';
  static const disconnectConfirmBody =
      'Messages will queue on this device until you reconnect to the radio.';
  static String connectedTo(String name) => 'Connected to $name';
  static const notConnectedTooltip = 'No radio connected';
  static const connectedTooltip = 'Radio connected';
}
