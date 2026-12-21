/// Every user-facing string lives here, so a second language becomes a data
/// change rather than a hunt through widgets. English only for v1.0.
abstract final class Strings {
  static const archivedChats = 'Archived';
  static const archiveChat = 'Archive chat';
  static const unarchiveChat = 'Unarchive chat';
  static String archivedCount(int count, int unread) =>
      '$count ${count == 1 ? 'chat' : 'chats'} · $unread unread';
  static const markUnread = 'Mark as unread';
  static const markedUnread = 'Marked unread';
  static const removeReminder = 'Clear unread reminder';
  static const starMessage = 'Star message';
  static const unstar = 'Remove star';
  static const starredMessages = 'Starred messages';
  static const searchThread = 'Search in chat';
  static const searchDay = 'Jump to date';
  static const searchChannelSender = 'Channel sender name';
  static const applySender = 'Apply';
  static const quoteReply = 'Reply with quote';
  static const savedMessages = 'Saved Messages';
  static const savedNotice =
      'Only on this phone. Clearing all chat history also removes saved messages.';
  static const emptySaved = 'Save a private note or reusable reply below.';
  static const savedCopied = 'Copied';
  static const copyFailedNote = 'Could not copy message.';
  static const deleteNote = 'Delete note';
  static const confirmDeleteNote = 'Delete this saved message?';
  static const insertText = 'Insert';
  static const newNote = 'Private note';
  static const saveNote = 'Save on phone';
  static const insertReply = 'Insert quick reply or saved message';
  static const templateTitle = 'Quick replies';
  static const templateHint =
      'These are the templates shown in chat. Saving replaces the list on this phone. Remove all to hide the replies.';
  static const templateNotice =
      'Customize quick replies in Settings → App → Quick replies.';
  static const templateSettingsHint = 'Edit the templates in the chat menu.';
  static String templateNumber(int n) => 'Reply $n';
  static const emptyTemplate = 'Enter a reply or remove this row.';
  static const addTemplate = 'Add reply';
  static const removeTemplate = 'Remove reply';
  static const resetTemplates = 'Restore defaults';
  static const saveTemplates = 'Save replies';
  static const quickReplies = [
    'Arrived safely.',
    'Heading back now.',
    'Please confirm receipt.',
    'Battery low, going offline.',
  ];
  static const insertLocation = 'Choose coordinates';
  static const previewLocation = 'Insert coordinates into draft?';
  static String partOverhead(int bytes, int extra) =>
      '$bytes text bytes + $extra numbering bytes.';
  static String extraWhitespace(int bytes) =>
      'Single spaces could save $bytes ${bytes == 1 ? 'byte' : 'bytes'}.';
  static const selectMessages = 'Select messages';
  static const messagesSaved = 'Added to Saved Messages';
  static String selectedCount(int n) => '$n selected';
  static const collapseParts = 'Collapse numbered parts';
  static const expandParts = 'Show original parts';
  static const compactSpacing = 'Compact message spacing';
  static const chatColor = 'Avatar colour';
  static const autoColor = 'Automatic colour';
  static const colorLabels = [
    'Blue',
    'Violet',
    'Pink',
    'Coral',
    'Gold',
    'Green',
    'Cyan',
    'Grey',
  ];
  static const pinnedChats = 'Pinned';
  static const pinChat = 'Pin chat';
  static const unpinChat = 'Unpin chat';
  static const chatOrganizeError = 'Could not save the chat change.';
  static String organizeChat(String title) => 'Organize $title';
  static const appName = 'Meshbase';
  static const appTagline = 'MeshCore companion for Android';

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

  static const mapAttribution = '© OpenStreetMap contributors';
  static const mapCopyrightUrl = 'https://www.openstreetmap.org/copyright';
  static const mapTileError =
      'Map tiles could not load. Check your connection.';
  static const mapTileLoading = 'Loading map…';
  static const mapStateLoadError =
      'Saved map view could not be loaded. Showing the default view.';
  static const mapRetryAction = 'Retry';
  static const mapEmptyTitle = 'No node locations yet';
  static const mapEmptyBody =
      'Advert locations appear here when your radio or contacts report them.';
  static const mapSelfLabel = 'You';
  static const mapOpenChatAction = 'Open chat';
  static const mapCenterAction = 'Center';
  static String mapVisibleCount(int count) =>
      count == 1 ? '1 shown' : '$count shown';
  static String mapSelfCount(int count) =>
      count == 1 ? '1 self' : '$count self';
  static const mapFiltersTooltip = 'Filter nodes';
  static const mapFilterTypesHeading = 'Node types';
  static const mapFilterLastSeenHeading = 'Last seen';
  static const mapFilterAllTime = 'All time';
  static const mapFilterOneHour = '1 hour';
  static const mapFilterOneDay = '24 hours';
  static const mapFilterSevenDays = '7 days';
  static const mapFilterThirtyDays = '30 days';
  static const mapFilterSixMonths = '6 months';
  static const mapFilterLastSeenHint =
      'Contacts without a last-heard time are hidden while a limit is active.';
  static const mapClearFiltersAction = 'Clear filters';
  static const mapFilteredEmptyTitle = 'No nodes match these filters';
  static const mapFilteredEmptyBody =
      'Adjust or clear the filters to see reported locations.';
  static const mapZoomInTooltip = 'Zoom in';
  static const mapZoomOutTooltip = 'Zoom out';
  static const mapFitMarkersTooltip = 'Fit plotted nodes';
  static const mapCenterOnSelfTooltip = 'Center on your radio';
  static const mapGoToMyLocationTooltip = 'Go to my location';
  static const mapPhoneLocationSemantics = 'Your location (phone)';
  static String mapPhoneLocationAge(String age) => 'phone location · $age';
  static const mapChatLabel = 'Chat';
  static const mapRepeaterLabel = 'Repeater';
  static const mapRoomServerLabel = 'Room server';
  static const mapSensorLabel = 'Sensor';
  static const mapUnknownLabel = 'Unknown';
  static const mapSearchTooltip = 'Search nodes';
  static const mapSearchHint = 'Search name or public-key prefix';
  static const mapSearchNoResults = 'No matching contacts';
  static const mapSearchNoLocation = 'No reported position';
  static const mapSearchNoLocationContext =
      'No reported position · node is in contacts';
  static const mapSearchHiddenByFilters = 'Hidden by filters';
  static const mapAppliedFiltersLabel = 'Applied filters';
  static String mapFilterRemoveSemantics(String label) =>
      'Remove filter $label';
  static String mapClusterSemantics(int count) =>
      '$count nodes in this area. Tap to zoom in.';
  static String mapStackSemantics(int count) =>
      '$count overlapping nodes. Tap to choose a node.';
  static String mapStackChooserTitle(int count) =>
      count == 1 ? '1 overlapping node' : '$count overlapping nodes';
  static const mapStackChooserHint = 'Choose a node to open its card.';
  static const mapStackChooserEmpty = 'No nodes here now';
  static const mapFilterKeyPrefixTitle = 'Public-key prefix';
  static const mapFilterKeyPrefixHint = '2–64 hex characters';
  static const mapFilterKeyPrefixInvalid = 'Enter 2–64 hex characters';
  static const mapLegendTitle = 'Map legend';
  static const mapMarkerCardTitle = 'Selected node';
  static const shareMeAction = 'Share me';
  static const contactSortTooltip = 'Sort contacts';
  static const contactSortLastHeard = 'Last heard';
  static const contactSortName = 'A–Z';
  static const contactSortLastModified = 'Last modified';
  static const contactSortAscending = 'Ascending';
  static const contactSortDescending = 'Descending';
  static const moveUpAction = 'Move up';
  static const moveDownAction = 'Move down';
  static const toolbarReorderHint = 'Drag to reorder';
  static const retryInlineAction = 'Retry';
  static const retryTooltip = 'Not sent. Tap to retry.';

  static const comingSoon = 'Coming soon';

  // Chat thread
  static String threadEmpty(String title) => 'No messages in $title';
  static String messagePlaceholder(String title) => 'Message $title...';
  static const messageShortPlaceholder = 'Message…';
  static String messageFieldSemantics(String title) => 'Message for $title';
  static String multipartHint(int parts) =>
      'Too long for one message. Will split into $parts parts.';
  static String multipartAccepted(int parts) =>
      'Long message split into $parts numbered parts. Each sends separately.';
  static String partBytesLeft(int left) => '$left B left in one message';
  static String messageByteCounter(int used, int max) => '$used / $max B';
  static String chatByteCounter(int used, int max) => '$used/$max';
  static String messageByteCounterSemantics(int used, int max) =>
      '$used of $max bytes used';
  static String bytesLeftShorten(int left) => '$left B left — shorten to send';
  static String bytesOverShorten(int over) => '$over B over — shorten to send';
  static String directBudgetExplanation(int maxBytes) =>
      'Direct messages allow $maxBytes bytes: the 160-byte text limit leaves '
      'room for the companion frame header.';
  static String channelBudgetExplanation(int maxBytes, int prefixBytes) =>
      'Channel messages allow $maxBytes bytes because your node name and '
      'colon take $prefixBytes bytes of the 160-byte text limit.';
  static String cliBudgetExplanation(int maxBytes) =>
      'CLI commands allow $maxBytes bytes of their own text, sent with the '
      'command type flag rather than as a direct message.';
  static const channelWarning = 'Names in channels are claimed, not verified.';
  static const channelWarningShort = 'Unverified names';
  static const channelSettings = 'Channel settings';
  static const channelInfoWarningTitle = 'Channel warning';
  static const channelClaimedSenderTooltip =
      'Claimed sender name — not verified';
  static const channelClaimedSenderSemantics =
      'Claimed sender name, not verified';
  static const channelInfoClaimedNamesTitle = 'Channel sender names';
  static const channelInfoClaimedNamesBody =
      'Channel messages carry only a name from the message text; there is no '
      'sender signature. The red shield-with-cross marks that claimed name as '
      'not verified.';
  static const channelInfoDirectNamesTitle = 'Direct message names';
  static const channelInfoDirectNamesBody =
      'Direct messages have no verification badge: the companion protocol '
      'exposes no signature or other proof that the sender is verified, so '
      'Meshbase never shows a green verified shield.';
  static const sendTooltip = 'Send';
  static const radioDisconnectedBar =
      'Radio not connected; messages will queue.';
  static String queuedMessagesWaiting(int count) => count == 1
      ? '1 message is waiting to send.'
      : '$count messages are waiting to send.';
  static const catchingUp = 'Catching up…';
  static const participantsTooltip = 'Participants';
  static String participantCount(int count) =>
      count == 1 ? '1 participant' : '$count participants';
  static const noParticipantsFound = 'No participants found';
  static const participantsClaimedNote =
      'Names are claimed by senders and not verified. Only messages seen on '
      'this device are listed.';
  static const moreTooltip = 'More';
  static const advertZeroHopOption = 'Advert · Zero Hop';
  static const advertFloodRoutedOption = 'Advert · Flood Routed';
  static const advertToClipboardOption = 'Advert · To Clipboard';
  static const advertQueuedZeroHop = 'Queued with radio — zero-hop';
  static const advertQueuedZeroHopBody =
      'The radio accepted the request into its outbound queue. '
      'Nearby reception is not confirmed.';
  static const advertFloodScope = 'default';
  static String advertQueuedFlood(String scope) =>
      'Queued with radio — flood (scope $scope)';
  static const advertQueuedFloodBody =
      'The radio accepted the request into its outbound queue. '
      'Scope controls which repeaters forward the advert; reception is not '
      'confirmed.';
  static const advertActionsTooltip = 'Advert actions';
  static const clipboardSuccessTitle = 'Success';
  static const clipboardSuccessBody = 'Copied to Clipboard';
  static const jumpToLatestTooltip = 'Jump to latest';
  static const retrySendAction = 'Retry sending';
  static String unreadMessages(int count) =>
      count == 1 ? '1 unread message' : '$count unread messages';
  static const unreadAbovePage = 'Unread messages above';
  static const threadEmptyHint = 'Send the first message below.';
  static const loadOlderMessages = 'Load older messages';

  // Thread overflow menus (see docs/chat-thread.md)
  static const channelInfo = 'Channel info';
  static const pathHashSize = 'Path hash size';
  static const regionScope = 'Region scope';
  static const shareMyContact = 'Share my LoRa contact';
  static const shareContactDialogTitle = 'Share your LoRa contact?';
  static String shareContactDialogBody(String name) =>
      'Everyone in this channel can add $name to their radio’s contacts with '
      'one tap. It goes out as a MeshCore contact link that other MeshCore '
      'apps can read.';
  static const shareAction = 'Share';
  static const contactShareNoName =
      'Set a node name on the radio before sharing your contact.';
  static const contactShareTooLong =
      'The contact link plus your node name is too long for one channel '
      'message. Shorten the node name and try again.';
  static const contactCardOwnBody =
      'Your LoRa contact card: people here can add your radio';
  static const contactCardReceivedBody =
      'LoRa contact card — tap to add this radio';
  static String contactCardSubtitle(int type, String keyHex) {
    final kind = switch (type) {
      1 => 'radio',
      2 => 'repeater',
      3 => 'room server',
      4 => 'sensor',
      _ => 'contact',
    };
    final key = keyHex.toUpperCase();
    final prefix = key.length >= 8
        ? '${key.substring(0, 4)} ${key.substring(4, 8)}'
        : key;
    return 'LoRa contact ($kind) · $prefix';
  }

  static String addContactFromCardBody(String name) =>
      'Add $name to your contacts? Contact cards travel as unsigned channel '
      'messages, so verify the name and public key first.';
  static String contactCardVerifyKey(String first, String last) =>
      'Public key: $first…$last. Compare this with the sender\'s own contact '
      'screen before adding.';
  static String contactCardSameNameWarning(String name) =>
      'A different contact named "$name" already exists with another key. '
      'This card may be an impersonation.';
  static String contactCardSameKeyUpdate(String name) =>
      'This key is already saved. Confirm to rename that contact to $name; '
      'its type and history are kept.';
  static const contactCardPrefixCollision =
      'Another contact already uses this key prefix on the radio, so both '
      'cannot be stored. Nothing was changed.';
  static const signedMessages = 'Signed messages';
  static const clearAllMessages = 'Clear all messages';
  static const muteConversation = 'Mute conversation';
  static const unmuteConversation = 'Unmute conversation';
  static const channelNotificationsTitle = 'Channel notifications';
  static const channelNotificationsNote =
      'Local only. Mentions only checks the message body after the claimed '
      'sender for @[your node name] or @your node name at a word boundary '
      '(case-insensitive). Names in channels are unauthenticated, so a match '
      'is spoofable and not proof you were addressed. Unread counts are '
      'unchanged.';
  static const notificationModeAll = 'All messages';
  static const notificationModeMentions = 'Mentions only';
  static const notificationModeMuted = 'Muted';
  static const requestTelemetry = 'Request telemetry';
  static const setPath = 'Set path';
  static const resetOutgoingPath = 'Reset outgoing path';
  static const fixFloodMode = 'Flood scope';

  static String bytesLeft(int left) => '$left bytes left';
  static const messageTooLong = 'Message is longer than 160 bytes';
  static String messageTooLongFor(int maxBytes) =>
      'Message is longer than $maxBytes bytes';

  // Delivery states, direct messages only.
  // Radio send state. Acceptance is not air delivery; only a matched ACK
  // (and firmware that supports one) earns an acknowledgement.
  static const statusQueued = 'Waiting to send';
  static const queuedWaitingLabel = 'Waiting to send';
  static const statusSent = 'Sent to radio';
  static const statusAcknowledged = 'Acknowledged (ACK)';
  static const statusFailed = 'No ACK';
  static const statusQueuedSemantics =
      'Waiting to send — not accepted by the radio yet';
  static const statusSentSemantics =
      'Sent to radio — accepted by the radio; no ACK matched yet';
  static const statusAcknowledgedSemantics =
      'Acknowledged (ACK) — radio matched an ACK; not a read receipt';
  static const statusFailedSemantics =
      'No ACK — no acknowledgement matched or the radio did not accept it';

  // Message info card (long press).
  static const notReported = 'Not reported';
  static const readParts = 'Read together';
  static const partsHint =
      'Grouped by numbering and sender details. The original messages are still in the chat.';
  static const messageInfoTimeLabel = 'Time';
  static const messageInfoStatusLabel = 'Status';
  static const messageInfoAttemptLabel = 'Attempt';
  static const messageInfoFromLabel = 'From';
  static const messageInfoToLabel = 'To';
  static const messageInfoClaimedSenderLabel = 'Claimed sender';
  static const messageInfoSenderLabel = 'Sender';
  static const messageInfoYou = 'You (this radio)';
  static const messageInfoSenderPrefixLabel = 'Sender prefix';
  static const messageInfoClaimedSenderProvenance =
      'Claimed name in the channel text; not verified.';
  static const messageInfoClaimedSenderUnavailable =
      'No claimed name was present in the channel text.';
  static const messageInfoChannelOutboundProvenance =
      'Sent from this radio through the channel; channel messages have no '
      'recipient ACK.';
  static const messageInfoDirectProvenance =
      'Direct thread for this radio contact; no signature is displayed here.';
  static const messageInfoSenderPrefixProvenance =
      'Four-byte prefix carried by the signed plaintext; the host frame '
      'exposes no signature.';
  static const messageInfoUnknownSender = 'Unknown sender';
  static const messageInfoUnknownRecipient = 'Unresolved recipient';
  static const messageInfoFrameSenderProvenance =
      'Peer public-key prefix carried by the received frame. It is not a '
      'saved radio contact.';
  static const messageInfoFrameSenderMissing =
      'This message view has no received frame prefix available.';
  static const messageInfoUnresolvedRecipientProvenance =
      'No matching radio contact is present in this app. The recipient '
      'cannot be identified from the thread title.';
  static const messageInfoSnrLabel = 'Received SNR';
  static const messageInfoSnrProvenance =
      'Measured by this radio on the received V3 or channel-data frame.';
  static const messageInfoSnrUnavailable =
      'Only received V3 contact/channel messages and channel-data frames carry '
      'SNR; sent and legacy frames do not.';
  static const messageInfoPathLabel = 'Incoming path metadata';
  static const messageInfoPathProvenance =
      'Encoded receive path_len from the flooded packet; metadata only, not '
      'the path bytes.';
  static const messageInfoPathDirect = 'Direct route (0xFF)';
  static const messageInfoPathDirectProvenance =
      'Receive path_len 0xFF: the radio reported a direct route; no flooded '
      'path metadata is present.';
  static const messageInfoPathUnavailable =
      'This legacy or non-V3 frame did not report incoming path metadata.';
  static const messageInfoAckTripLabel = 'ACK trip time';
  static const messageInfoAckTripProvenance =
      'Reported by the radio in SEND_CONFIRMED for the matched direct ACK.';
  static const messageInfoAckTripUnavailable =
      'Only a direct acknowledged message with a matched radio ACK reports a '
      'trip time. Channels and CLI have no recipient ACK.';
  static const messageInfoStatusQueuedProvenance =
      'Waiting to send; the radio has not accepted it yet.';
  static const messageInfoStatusSentProvenance =
      'Accepted by the radio; no direct ACK has matched yet.';
  static const messageInfoStatusAcknowledgedProvenance =
      'The radio matched an ACK for this direct send; not a read receipt.';
  static const messageInfoStatusFailedProvenance =
      'No confirmation by the radio timeout or a local send failure.';
  static const messageInfoChannelStatusProvenance =
      'Local radio send state only; channel messages have no recipient ACK.';
  static const messageInfoCliStatusProvenance =
      'Local radio send state only; CLI commands have no recipient ACK.';
  static const messageInfoChannelNoAck =
      'Channel messages have no recipient ACK.';
  static const messageInfoCliNoAck = 'CLI commands have no recipient ACK.';
  static String messageInfoSnrValue(double value) =>
      '${value.toStringAsFixed(2)} dB';
  static String messageInfoPathValue(int hops, int hashSize, int encoded) {
    final hopText = hops == 1 ? '1 hop' : '$hops hops';
    final hashText = '$hashSize-byte ${hashSize == 1 ? 'hash' : 'hashes'}';
    final hex = encoded.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '$hopText · $hashText · pathLength 0x$hex';
  }

  static String messageInfoAckTripValue(int milliseconds) => '$milliseconds ms';

  // Chat list
  static const channelsSection = 'Channels';
  static const directMessagesSection = 'Direct messages';
  static const noMessagesYet = 'No messages yet';
  static const newChatTooltip = 'New chat';
  static const newChatTitle = 'New direct message';
  static const searchMatch = 'Matching message';
  static const clearSearch = 'Clear search';
  static const missingSearchHit = 'This message is no longer available.';
  static const searchMessagesTitle = 'Search messages';
  static const searchMessagesHint = 'Words in a message';
  static const noMessagesMatch = 'No messages match';
  static const noMessagesMatchBody =
      'Try a different word. Search covers the history stored on this phone.';
  static const searchUnavailableTitle = 'Search unavailable';
  static const searchUnavailableBody =
      'This session has no local history store to search.';
  static const noChatContacts = 'No contacts to message yet.';
  static const unknownNode = 'Unknown node';
  static const you = 'You';

  // Contacts
  static const clearContactSearch = 'Clear search';
  static const contactsSearchHint = 'Search contacts';
  static const noContactsMatch = 'No contacts match that search';
  static const contactType = 'Type';
  static const publicKeyLabel = 'Public key';
  static const lastHeardLabel = 'Last heard';
  static const positionLabel = 'Position';
  static const messageAction = 'Message';
  static const messageUnavailable = 'Chat unavailable for this contact type';
  static const resetPathAction = 'Reset path';
  static const contactInfoAction = 'Contact info';
  static const removeContactAction = 'Remove contact';
  static const cancelAction = 'Cancel';
  static const removeAction = 'Remove';
  static const removeContactConfirmTitle = 'Remove this contact?';
  static const removeContactConfirmBody =
      'The contact is removed from the radio and this device. Its message '
      'history stays on this device.';
  static const copiedToClipboard = 'Copied';
  static const copiedClearsIn = 'Copied. Clipboard clears in 30 s.';
  static const copyAction = 'Copy';
  static const copyFailed = 'Could not copy to clipboard';
  static const copyAllAction = 'Copy all';
  static String copyFieldValue(String label) => 'Copy $label';
  static const closeAction = 'Close';
  static const revealAction = 'Reveal';
  static const hideAction = 'Hide';
  static const screenLockFailed =
      'Screen lock was not confirmed. Nothing sensitive was shown.';
  static const screenLockRequired =
      'Set a screen lock on this phone before viewing private keys.';
  static const pathUnknown = 'Path: Flood (unknown)';
  static String contactCount(int count) =>
      count == 1 ? '1 contact' : '$count contacts';

  /// `last msg SNR +7.3 dB` — dB only, never dBm or RSSI. Negative values
  /// keep their sign; zero is still a reported value.
  static String lastMsgSnr(double value) {
    var text = value.toStringAsFixed(1);
    if (text == '-0.0') text = '0.0';
    return 'last msg SNR ${text.startsWith('-') ? text : '+$text'} dB';
  }

  // Settings
  static const appTab = 'App';
  static const meshCoreTab = 'MeshCore';
  static const sectionDevice = 'Device';
  static const sectionRadio = 'Radio';
  static const sectionBatteryStorage = 'Battery & storage';
  static const sectionNetwork = 'Network';
  static const sectionAppearance = 'Appearance';
  static const sectionChat = 'Chat';
  static const sectionToolbar = 'Main tab toolbar';
  static const toolbarTitle = 'Toolbar icons';
  static const toolbarHint =
      'Optional icons shown beside the advert menu on Chats, Contacts, Map and '
      'Settings. The three-dot advert menu always stays and is not reorderable.';
  static const toolbarDefaultsHint =
      'Defaults: Bluetooth and Signal info on, LoRa scan off.';
  static const toolbarBluetoothLabel = 'Bluetooth';
  static const toolbarBluetoothHint = 'Connect or disconnect the radio';
  static const toolbarSignalLabel = 'Signal info';
  static const toolbarSignalHint = 'BLE link, radio RF stats and battery';
  static const toolbarScanLabel = 'LoRa scan';
  static const toolbarScanHint = 'Scan nearby repeaters and sensors';
  static const clearHistoryLabel = 'Clear message history';
  static const clearHistoryHint =
      'Delete all local messages and queued sends. Contacts, channels and settings stay.';
  static const clearHistoryConfirmTitle = 'Clear all message history?';
  static const clearHistoryConfirmBody =
      'This deletes every local message, unread mark and queued send on this device. Contacts, channels and settings are kept. This cannot be undone.';
  static const clearHistoryConfirmAction = 'Clear history';
  static const clearHistoryDone = 'Message history cleared';
  static const clearHistoryFailed =
      'Could not clear message history. Nothing was deleted.';
  static const sectionAbout = 'About';
  static const themeLabel = 'Theme';
  static const themeDark = 'Dark';
  static const themeLight = 'Light';
  static const themeSystem = 'System';
  static const themeModeHint = 'Dark is the default. System follows the phone.';
  static const accentLabel = 'Accent colour';
  static const accentHint =
      'Curated highlight colours tuned for both light and dark themes.';
  static const accentGreen = 'Green (default)';
  static const accentBlue = 'Blue';
  static const accentTeal = 'Teal';
  static const accentAmber = 'Amber';
  static const accentRose = 'Rose';
  static const accentViolet = 'Violet';
  static const hidePreviewsLabel = 'Hide message previews';
  static const hidePreviewsHint =
      'Notifications only say "New message"; sender and text stay in the app.';
  static const chatTextSizeLabel = 'Text size';
  static const chatTextSizeHint =
      'Only message text inside chat bubbles changes.';
  static const chatTextSizeSmall = 'Small';
  static const chatTextSizeDefault = 'Default';
  static const chatTextSizeLarge = 'Large';
  static const chatTextSizeExtraLarge = 'Extra large';
  static const deliveryStatusDisplayLabel = 'Delivery status display';
  static const deliveryStatusDisplayHint =
      'Compact keeps the current icons. Descriptive adds an explicit label '
      'and larger, distinct icons for every delivery state.';
  static const deliveryStatusDisplayCompact = 'Compact';
  static const deliveryStatusDisplayDescriptive = 'Descriptive';
  static const versionLabel = 'Version';
  static const licencesLabel = 'Licences';
  static const firmwareLabel = 'Firmware';
  static const nodeNameLabel = 'Node name';
  static const localNameLabel = 'Local name';
  static const localNameEditAction = 'Edit local name';
  static const nodeNameEditAction = 'Edit node name';
  static const nodeNameSaveHint =
      'Saved to the radio contact list. A newer advert can replace it.';
  static const contactPartialSave =
      'Radio changes saved. The local name could not be saved. Tap Save again to retry.';
  static const localNameHint =
      'Shown only on this phone; overrides the node name in the app.';
  static const deviceLabel = 'Device';
  static const connectionLabel = 'Connection';
  static const connected = 'Connected';
  static const disconnected = 'Disconnected';
  static const connecting = 'Connecting';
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
  static const usbExperimental = 'USB serial · Experimental';
  static const usbNotice =
      'Choose your USB companion and allow access when Android asks. Reconnect manually after unplugging. Connecting replaces the remembered Bluetooth link.';
  static const usbEmpty =
      'No USB devices found. Connect a USB companion with a data cable and refresh.';
  static const usbFailed =
      'Could not read USB devices. Check USB host support and retry.';
  static const tcpExperimental = 'TCP / Wi-Fi · Experimental';
  static const tcpNotice =
      'Use a companion with TCP enabled on a trusted network. This link sends data without encryption. Reconnect manually if the link drops. Connecting replaces the remembered Bluetooth link.';
  static const tcpHost = 'Host or IP address';
  static const tcpPort = 'Port';
  static const transportFailed =
      'Could not connect. Check the radio and connection settings, then try again.';
  static const connectRadio = 'Connect radio';
  static const skipOnboarding = 'Continue without a radio';
  static const onboardingSaveFailed =
      'Could not save setup progress. Retry to save this step without repeating any radio changes.';
  static const onboardingTitle = 'Set up your radio';
  static const onboardingSkipAction = 'Skip setup';
  static String onboardingStep(int step, int total) => 'Step $step of $total';
  static const onboardingRadioTitle = 'Choose radio settings';
  static const onboardingRadioBody =
      'Pick a starter preset for your local mesh, keep the radio as it is, or '
      'open Custom to edit the settings yourself.';
  static const onboardingPresetSnapshot =
      'MeshCore docs snapshot (2026-12-18) plus the Meshbase India preset. '
      'Suggestions only — not a legal, regulatory or network check. Check the '
      'preset for your local mesh before applying.';
  static const onboardingRadioReadback = 'Radio reports';
  static const onboardingApplyPresetAction = 'Apply preset';
  static const onboardingKeepCurrentAction = 'Keep current';
  static const onboardingCustomAction = 'Custom…';
  static const onboardingPresetApplied = 'Preset applied and read back.';
  static const onboardingPresetNotApplied =
      'The radio still reports different settings. The preset was not '
      'confirmed; check the read-back above before trying again.';
  static const onboardingPresetUnconfirmed =
      'The radio did not confirm the preset. It may already be applied; check '
      'the read-back above before trying again.';
  static const onboardingPresetPathHashUnsupported =
      'Preset applied and read back. This firmware does not support path-hash '
      'settings, so the path hash was left unchanged.';
  static const onboardingPresetPathHashUnconfirmed =
      'Preset applied and read back. The path-hash setting was not confirmed; '
      'check it in Radio settings.';
  static const onboardingNameTitle = 'Name this node';
  static const onboardingNameBody =
      'Other nodes see this name, 1–31 UTF-8 bytes. Saving writes the name and '
      'sends one zero-hop advert after it.';
  static const onboardingSaveNameAction = 'Save name and continue';
  static const onboardingNameSaved = 'Name saved.';
  static const onboardingNameUnconfirmed =
      'The radio did not confirm the new name. It may already be saved; check '
      'Radio settings before trying again.';
  static const onboardingNameAdvertUnconfirmed =
      'The name was read back, but the advert was not confirmed. You can send '
      'an advert from Radio settings.';
  static const onboardingNameBytes = '1 to 31 UTF-8 bytes';
  static const onboardingChannelTitle = 'Join the Public channel';
  static const onboardingChannelBody =
      'Public is the shared MeshCore channel. Meshbase reads every channel '
      'slot first and never overwrites a slot that already has content.';
  static const onboardingChannelReading = 'Checking channel slots…';
  static const onboardingChannelReadFailed =
      'Could not read the channel slots. Nothing was changed.';
  static const onboardingChannelCheckAgainAction = 'Check again';
  static String onboardingChannelJoined(int slot) =>
      'Public is already on this radio in slot $slot.';
  static String onboardingChannelOtherPublic(int slot) =>
      'A different channel named Public already exists in slot $slot; it was '
      'left unchanged.';
  static String onboardingChannelFree(int slot) =>
      'Public is not set up. Slot $slot is empty and can hold it.';
  static const onboardingChannelAddAction = 'Add Public channel';
  static const onboardingChannelAdded = 'Public added and read back.';
  static const onboardingChannelUnconfirmed =
      'The radio did not confirm the Public channel. It may already be '
      'applied; check Channels before trying again.';
  static const onboardingChannelSlotTaken =
      'That channel slot is no longer empty. Nothing was written; check the '
      'slots again.';
  static const onboardingChannelFull =
      'Every channel slot is in use. Public was not added.';
  static const onboardingChannelUnknown =
      'Some channel slots could not be read, so Public was not changed. Check '
      'again, or manage channels later.';
  static const onboardingAddContactAction = 'Add a first contact (optional)';
  static const onboardingAddContactHint =
      'Opens the same contact form as Contacts. You can skip this and add '
      'contacts later.';
  static const onboardingFinishTitle = 'Ready to go';
  static const onboardingContinueAction = 'Continue';
  static const onboardingFinishBody =
      'Setup is complete. You can change radio settings, the node name and '
      'channels later.';
  static const onboardingFinishAction = 'Finish';
  static const connectRadioBody =
      'Pair a MeshCore companion radio over Bluetooth. Chats, contacts and '
      'history are kept on this phone.';
  static const scanForRadios = 'Scan for radios';
  static const scanningForRadios = 'Scanning…';
  static const advancedToolsNote =
      'These talk to the radio directly. Every input is checked against the '
      'firmware limits before anything is sent.';
  static const contactDetailsSection = 'Details';
  static const radiosNearby = 'Radios nearby';
  static const noRadiosFound =
      'No MeshCore radios found. Check the radio runs BLE companion firmware '
      'and is close to the phone (the Heltec V3 Bluetooth range is short).';
  static const bluetoothPermissionDenied =
      'Bluetooth permission is needed to scan for radios.';
  static const bluetoothOff =
      'Bluetooth is off. Turn it on to scan for radios.';
  static const scanFailed =
      'Could not start scanning. Check Bluetooth and try again.';
  static const scanWhileConnected =
      'Already connected to a radio. Disconnect it before scanning for another.';
  static String connectingTo(String name) => 'Connecting to $name…';
  static const pairingHint =
      'If your phone asks to pair, enter the radio\'s PIN. The default is '
      '123456; a radio with a screen shows its own code.';
  static const connectFailed = 'Could not connect';
  static const disconnectAction = 'Disconnect';
  static const disconnectConfirmTitle = 'Disconnect from radio?';
  static const disconnectConfirmBody =
      'Sent messages with no ACK will not be retried, and new messages will '
      'queue on this device until you reconnect to the radio.';
  static String reconnectingIn(int seconds) => 'Reconnecting in $seconds s';
  static const connectNowAction = 'Connect now';
  static const reconnectNowAction = 'Reconnect now';
  static String connectedTo(String name) => 'Connected to $name';
  static const radioConnectionTooltip = 'Radio connection';
  static const radioConnectingTooltip = 'Radio connection: connecting';
  static const notConnectedTooltip = radioConnectionTooltip;
  static const connectedTooltip = radioConnectionTooltip;
  static const radioConnectedState = 'Connected';
  static const radioNotConnectedState = 'Not connected';
  static String unreadCountSemantics(int count) =>
      count == 1 ? '1 unread message' : '$count unread messages';
  static const jumpToUnreadTooltip = 'Jump to unread';
  static const endOfHistory = 'End of history';
  static const olderMessagesFailed = 'Could not load older messages.';
  static const retryOlderAction = 'Retry';
  static const unreadPreviewRetry = 'Retry';

  // Radio settings, tools and maintenance.
  static const sectionTools = 'Tools';
  static const sectionMaintenance = 'Maintenance';
  static const sectionAdvanced = 'Advanced';
  static const radioSettingsTitle = 'Radio settings';
  static const cliConsoleTitle = 'CLI console';
  static const statsTitle = 'Statistics';
  static const customVarsTitle = 'Custom variables';
  static const saveAction = 'Save';
  static const sendAction = 'Send';
  static const refreshAction = 'Refresh';
  static const cliHint = 'CLI command';
  static const cliWelcome = 'Commands run on the radio; replies appear here.';
  static const cliErrorPrefix = 'Error: ';
  static const repeatRow = 'Client repeat';
  static const txPowerRow = 'TX power (dBm)';
  static const locationRow = 'Location';
  static const locationNotSet = 'Not set';
  static const locationPickerTitle = 'Choose location';
  static const locationPickerCentreLabel = 'Map centre';
  static const locationUseCurrentAction = 'Use current location';
  static const locationEnterManuallyAction = 'Enter manually';
  static const locationSetAction = 'Set location';
  static const locationManualTitle = 'Enter coordinates';
  static const locationManualApplyAction = 'Apply';
  static const latitudeLabel = 'Latitude';
  static const longitudeLabel = 'Longitude';
  static const locationPermissionDenied = 'Location permission denied';
  static const locationServicesDisabled = 'Turn on location services';
  static const locationUnavailable = "Couldn't get current location";
  static const locationSettingsAction = 'Settings';
  static const sendAdvertZeroHop = 'Send advert (zero-hop)';
  static const sendAdvertFlood = 'Send advert (flood)';
  static const pathHashModeRow = 'Path hash mode';
  static const pathHashModeHint = '0 = 1 byte, 1 = 2 bytes, 2 = 3 bytes';
  static const floodScopeRow = 'Default flood scope';
  static const floodScopeNotReported = 'Not reported';
  static const floodScopeHint = 'Name,16-byte key in hex (empty clears)';
  static const autoAddRow = 'Auto-add config';
  static const autoAddHint =
      'Mask (bit0 overwrite, bit1 chat, bit2 repeater, bit3 room, bit4 sensor), '
      'max hops';
  static const otherParamsRow = 'Other parameters';
  static const otherParamsHint =
      'manual add (0/1), telemetry mode, advert location policy, multi-acks';
  static const tuningRow = 'Tuning parameters';
  static const tuningHint = 'RX delay, airtime factor (milli-units)';
  static const allowedRepeatRow = 'Allowed repeat frequencies';
  static const noRepeatRanges = 'No repeat ranges reported';
  static const pinRow = 'BLE PIN';
  static const pinHint = 'Six digits, or 0';
  static const confirmPinTitle = 'Confirm the BLE PIN';
  static const pinMismatch = 'The two PINs do not match.';
  static const disablePinTitle = 'Remove the BLE pairing PIN?';
  static const disablePinBody =
      'With a PIN of 0, any phone within Bluetooth range can connect to this '
      'radio without pairing. Anyone who connects can also reach the identity '
      'key export in the maintenance menu. Only continue if you trust '
      'everyone nearby.';
  static const disablePinAction = 'Remove PIN';
  static const exportPrivateKeyRow = 'Export private key';
  static const importPrivateKeyRow = 'Import private key';
  static const privateKeyHint = '128 hex characters';
  static const importPrivateKeyConfirmTitle = 'Replace the radio identity?';
  static const importPrivateKeyConfirmBody =
      'The radio will adopt this private key as its node identity. Every '
      'contact that knows the current identity will see a different node, and '
      'the old identity cannot be recovered from the app.';
  static const importPrivateKeyAction = 'Replace identity';
  static const exportedKeyTitle = 'Private key';
  static const exportPrivateKeyConfirmTitle = 'Export the private key?';
  static const exportPrivateKeyConfirmBody =
      'This shows the radio\'s private identity key. Anyone who sees it can '
      'impersonate this node permanently, and the clipboard keeps it until it '
      'is cleared. Only continue if nobody else can see your screen.';
  static const exportPrivateKeyAction = 'Export key';
  static const disabledFeature = 'This radio firmware disables that feature.';
  static const rebootRow = 'Reboot radio';
  static const rebootConfirmTitle = 'Reboot the radio?';
  static const rebootConfirmBody =
      'The radio restarts and the Bluetooth link drops.';
  static const factoryResetRow = 'Factory reset';
  static const factoryResetConfirmTitle = 'Factory-reset the radio?';
  static const factoryResetConfirmBody =
      'This erases the radio\'s contacts, channels and settings.';
  static const customVarsEmpty = 'The radio reports no custom variables.';
  static const statsCore = 'Core';
  static const statsRadio = 'Radio';
  static const statsPackets = 'Packets';
  static const uptimeRow = 'Uptime';
  static const errFlagsRow = 'Error flags';
  static const outboundQueueRow = 'Outbound queue';
  static const noiseFloorRow = 'Noise floor';
  static const lastRssiRow = 'Last RSSI';
  static const lastSnrRow = 'Last SNR';
  static const txAirRow = 'TX airtime';
  static const rxAirRow = 'RX airtime';
  static const recvRow = 'Received';
  static const sentRow = 'Sent';
  static const sentFloodRow = 'Sent flood';
  static const sentDirectRow = 'Sent direct';
  static const recvFloodRow = 'Received flood';
  static const recvDirectRow = 'Received direct';
  static const recvErrorsRow = 'Receive errors';
  static const invalidValue = 'Not a valid value';
  static const firmwareUnsupported =
      "This radio's firmware does not support this.";
  static const noRadioForTools = 'Connect a radio to use its tools.';
  static const changeApplied = 'Saved';
  static const nodeNameSaved = 'Node name saved';
  static const localNameSaved = 'Local name saved';
  static const loading = 'Loading…';
  static const loadFailed = 'Could not read that from the radio';
  static const notAvailableOnFirmware = 'Not available on this firmware';
  static const commandSent = 'Command sent';
  static const historyRecoveredNotice =
      'The history database could not be opened. A fresh one was started and '
      'the old file was kept as a backup.';
  static String radioHistoryArchived(String oldRadio, String newRadio) =>
      'History from $oldRadio was archived before connecting to $newRadio.';
  static String linkStatusConnectedTo(String name) => 'Connected to $name';
  static String linkStatusReconnectingTo(String name) =>
      'Reconnecting to $name…';

  // Contact / node tools.
  static const contactToolsSection = 'Node tools';
  static const adminSection = 'Admin';
  static const repeaterManagedNote =
      'Repeaters and sensors cannot receive chat messages. Log in with the '
      'node password, then send CLI commands.';
  static const roomPostNeedsLogin =
      'Room servers ignore posts until you log in with the room password.';
  static const cliOnlyThreadNotice =
      'This node only accepts CLI commands after login. Use its contact page '
      'to log in and send commands.';
  static const sendCommandAction = 'Send CLI command';
  static const remoteCliHint =
      'CLI command (replies appear in the conversation)';
  static const telemetryAction = 'Request telemetry';
  static const telemetryHistory = 'Telemetry history';
  static const telemetryClearTitle = 'Clear telemetry history?';
  static String telemetryClearBody(String name) =>
      'Delete saved telemetry for $name from this phone?';
  static const telemetryNoHistory = 'No readings yet';
  static const telemetryStart =
      'Request telemetry to start a local history. Readings may include location.';
  static const telemetryReceipts = 'Received on this phone';
  static const telemetryNeedMore = 'Request another reading to see a trend.';
  static String telemetryRange(String min, String max) =>
      'Low $min  ·  High $max';
  static String telemetryGraphDescription(
    int count,
    String start,
    String end,
  ) => '$count readings, from $start to $end';
  static const telemetryTitle = 'Telemetry';
  static const pathDiscoveryAction = 'Discover path';
  static const advertPathAction = 'Advert path';
  static const statusAction = 'Request status';
  static const loginAction = 'Log in';
  static const logoutAction = 'Log out';
  static const binaryAction = 'Binary request';
  static const anonAction = 'Anonymous request';
  static const shareContactAction = 'Share contact';
  static const exportContactAction = 'Export contact';
  static const importContactAction = 'Import advert packet';
  static const addContactAction = 'Add by public key';
  static const noResponse = 'No reply from the radio';
  static const responseTitle = 'Response';
  static const rawHexLabel = 'Raw data (hex)';
  static const passwordHint = 'Password (max 15 characters)';
  static const rememberPasswordLabel = 'Remember password';
  static const rememberPasswordHint =
      'Save this password securely on this phone for the next login.';
  static const passwordRememberFailed = 'Could not remember the password';
  static const loginSuccess = 'Logged in';
  static const loginFailed = 'Login failed';
  static const loggedOut = 'Logged out';
  static const sharedAction = 'Contact advert sent';
  static const packetHexHint = 'Hex packet bytes (at least 98)';
  static const publicKeyHexHint = '64 hex characters (32 bytes)';
  static const contactNameHint = 'Contact name';
  static const contactTypeHint = 'Type: 1 chat, 2 repeater, 3 room, 4 sensor';
  static const exportedContactTitle = 'Contact packet';
  static const pathOutLabel = 'Out path';
  static const pathInLabel = 'In path';
  static const advertPathReceivedLabel = 'Received';
  static const importSent = 'Import sent';
  static const addContactTitle = 'Add contact';
  static const importContactTitle = 'Import contact';
  static const scanContactQr = 'Scan contact QR';
  static const showMyContactQr = 'Show my contact QR';
  static const contactQrTitle = 'Contact QR';
  static const scanQrTab = 'Scan';
  static const myQrTab = 'My QR';
  static const scanQrInstruction =
      'Point the camera at a MeshCore contact QR code.';
  static const scanAgainAction = 'Scan again';
  static const addScannedContactAction = 'Add contact';
  static const contactQrAdded = 'Contact added';
  static const contactQrUpdated = 'Contact updated';
  static const myQrNote =
      'Scan this from Meshbase or the MeshCore app to add this node.';
  static const myQrNeedsRadioTitle = 'No node identity yet';
  static const myQrNeedsRadioBody =
      'Connect a MeshCore radio to show your contact QR code.';
  static const myQrUnusable =
      'The radio did not report a usable node name and public key.';
  static const cameraAccessTitle = 'Camera access needed';
  static const cameraAccessBody =
      'Meshbase uses the camera only to scan contact QR codes.';
  static const allowCameraAction = 'Allow camera';
  static const openSettingsAction = 'Open settings';
  static const cameraUnavailable = 'Camera unavailable';
  static const cameraTryAgainAction = 'Try again';
  static const qrNotContact = 'That QR code is not a MeshCore contact code.';
  static const qrChannelNotSupported =
      'To add this channel, open Channels and tap Scan channel QR.';
  static const scanChannelQr = 'Scan channel QR';
  static const shareChannelQr = 'Show saved channel QR';
  static const channelQrInvalid =
      'This isn’t a valid MeshCore channel QR code.';
  static const channelQrConfirm =
      'Add this channel to an empty slot on the connected radio?';
  static const channelQrWarning =
      'Anyone who scans this code can read and send channel messages. Share it only with people you trust.';
  static const channelQrDuplicate =
      'This channel name or key is already on the radio.';
  static const channelQrUnread =
      'Couldn’t verify an empty channel slot. Refresh and try again.';
  static String channelQrScope(String scope) =>
      'Region scope: $scope. Adding this channel leaves the radio’s flood scope unchanged.';
  static const qrMissingField =
      'That contact QR code is missing a name, public key or type.';
  static const qrNameTooLong =
      "That contact name is longer than the radio's 31-byte limit.";
  static const qrInvalidPublicKey =
      'That contact QR code has an invalid public key.';
  static const qrInvalidType =
      'That contact QR code has an unsupported contact type.';
  static String contactQrSemantics(String name) => 'Contact QR code for $name';
  static const dataHexHint = 'Hex data';
  static const channelsTitle = 'Channels';
  static const addChannelAction = 'Add channel';
  static const channelsEmpty = 'No channels on the radio yet.';
  static const noFreeChannel = 'No free channel slot on the radio';
  static const channelSendData = 'Send channel data';
  static const channelSendDataKey = 'Key';
  static String channelSlot(int index) => 'slot $index';
  static const channelEditTitle = 'Edit channel';
  static const channelNameHint = 'Channel name';
  static const channelKeyHint = '16-byte key in hex';
  static const replaceChannelKeyAction = 'Replace key';
  static const channelKeyStoredHint =
      'The key is hidden. Use Replace key or Generate key.';
  static const generateKeyAction = 'Generate key';
  static const hashtagKeyAction = 'Hashtag key';
  static const invalidHashtagName = 'A hashtag channel name starts with #';
  static const invalidChannelName = 'Name must be 1..31 bytes';
  static const invalidChannelKey = 'Key must be 32 hex characters';
  static const channelDataType = 'Data type';
  static const channelDataTypeHint = 'Hex, 1..FFFF';
  static const channelDataPayload = 'Payload';
  static const editContactAction = 'Edit contact';
  static const contactFlagsSection = 'Flags';
  static const favouriteLabel = 'Favourite';
  static const addFavouriteAction = 'Add to favourites';
  static const removeFavouriteAction = 'Remove from favourites';
  static const favouriteAdded = 'Added to favourites';
  static const favouriteRemoved = 'Removed from favourites';
  static const telemetryBaseLabel = 'Allow base telemetry';
  static const telemetryLocationLabel = 'Allow location telemetry';
  static const telemetryEnvironmentLabel = 'Allow environment telemetry';
  static const remoteCliLabel = 'Allow remote CLI';
  static const pathSection = 'Path';
  static const pathUnknownLabel = 'Path unknown (flood sends)';
  static const pathHashSizeLabel = 'Path hash size';
  static const pathHexLabel = 'Path bytes (hex)';
  static const pathHexHint = 'Empty means a direct zero-hop path';
  static const refreshContactAction = 'Refresh from radio';
  static const lastModifiedLabel = 'Last modified (radio clock)';
  static const pathBytesLabel = 'Path bytes';
  static const pathBytesCaption = 'Radio-reported contact route';
  static const flagsLabel = 'Flags';
  static const flagsCaption = 'App controls on this phone';
  static const positionCaption = 'Most recent advert position';
  static const tracePathAction = 'Trace path';
  static const tracePathNeedsPath =
      'Set a known path on this contact before tracing it.';
  static const traceHopsLabel = 'Hops';
  static const traceFinalLabel = 'SNR to node';
  static const applyPathAction = 'Use this path';
  static const pathApplied = 'Path saved on the radio';
  static const cliTranscriptAction = 'CLI transcript';
  static const telemetryEmpty = 'The response carried no telemetry.';
  static const selfTelemetryAction = 'Self telemetry';
  static const selfTelemetryTitle = 'Self telemetry';
  static const cliNeedsLogin = 'Log in to this node to send CLI commands.';
  static const cliPageTitle = 'CLI';
  static const cliEmpty = 'No CLI commands or replies yet.';
  static const cliPlaceholder = 'Command...';
  static const signedSenderLabel = 'Sender prefix';
  static const signedMessagesNote =
      'The companion protocol can receive signed direct messages but cannot '
      'send them, so there is nothing to switch on here.';
  static const removeChannelAction = 'Remove channel';
  static const removeChannelConfirmTitle = 'Remove this channel?';
  static const removeChannelConfirmBody =
      'The radio slot is cleared. Message history stays on this device.';
  static const clearMessagesConfirmTitle = 'Clear all messages?';
  static const clearMessagesConfirmBody =
      'This deletes the conversation from this device. It cannot be undone.';
  static const channelKeyLabel = 'Channel key';
  static const channelHashLabel = 'Channel hash';
  static const slotLabel = 'Slot';
  static const sessionScopeRow = 'Session flood scope';
  static const defaultScopeLabel = 'Default flood scope';
  static const useDefaultScopeAction = 'Use default scope';
  static const unscopedAction = 'Send unscoped';
  static const setSessionKeyAction = 'Set session key';
  static const sessionKeyHint = '16-byte key in hex';
  static const scopeApplied = 'Scope set for this session';
  static const floodScopeAction = 'Flood scope';
  static const pathHashModeSaved = 'Path hash mode saved';
  static const pinTakesEffectAtBoot =
      'The new PIN is saved and becomes active after the radio reboots.';
  static const deviceTimeRow = 'Device time';
  static const setTimeToNowAction = 'Set to phone time';
  static const timeReadTitle = 'Radio clock';
  static const timeZeroLabel =
      'The radio reported 1970-01-01 00:00:00 (not set).';
  static const timeNotReadLabel =
      'The radio acknowledged the set, but no clock was read back.';
  static const timeSet = 'Radio clock set';
  static const timeSetClosedAck =
      'The radio acknowledged the set, but the link closed before the clock '
      'could be read back.';
  static const repeatNeedsAllowedFrequency =
      'Repeat is only allowed on an allowed repeat frequency.';
  // Bounds from the firmware's CMD_SET_RADIO_PARAMS / TX power handlers.
  static const freqRangeHint = '150.000 to 2500.000 MHz';
  static const bwRangeHint = '7.000 to 500.000 kHz';
  static const sfRangeHint = 'SF 5 to 12';
  static const crRangeHint = 'CR 5 to 8';
  static const radioParamsWarningTitle = 'Change radio parameters?';
  static const radioParamsWarningBody =
      'Changing frequency, bandwidth, spreading factor, coding rate or TX '
      'power can cut this radio off from the local mesh and the current '
      'network. Bluetooth stays connected. The firmware applies the new '
      'parameters immediately, '
      'without a reboot or flash. The accepted ranges are firmware bounds '
      'only, not regulatory or regional approval.';
  static const radioParamsWarningAction = 'Apply parameters';
  static const radioParamsUnconfirmed =
      'The radio did not confirm the new parameters. They may already be '
      'applied. Check the radio settings before trying again.';
  static const locationRangeHint = 'Latitude ±90, longitude ±180 degrees';
  static const txPowerRangeError = 'TX power is outside the radio range';
  static const txPowerUnit = 'dBm';
  static const frequencyUnit = 'MHz';
  static const bandwidthUnit = 'kHz';
  static const spreadingFactorUnit = 'SF';
  static const codingRateUnit = 'CR';
  static const pathHashModeUnit = 'bytes';
  static const frequencyRangeInUnit = '150.000 to 2500.000';
  static const bandwidthRangeInUnit = '7.000 to 500.000';
  static const spreadingFactorRangeInUnit = '5 to 12';
  static const codingRateRangeInUnit = '5 to 8';
  static const pathHashModeRangeInUnit = '1, 2 or 3 bytes';
  static const locationCoordinatesHelper =
      'Latitude, longitude in decimal degrees · e.g. 30.78838, -97.44500';
  static const locationLatitudeHelper = 'Latitude · -90 to 90, e.g. 30.78838';
  static const locationLongitudeHelper =
      'Longitude · -180 to 180, e.g. -97.44500';
  static const locationNotAdvertised = 'Not advertised';
  static const advancedToolsTitle = 'Advanced tools';
  static const signDataAction = 'Sign data';
  static const signDataHint =
      'Data bytes in hex (up to the radio signing limit)';
  static const signResultTitle = 'Signature';
  static const signatureLabel = 'Signature';
  static const signatureCaption = 'Radio signing result';
  static const rawDataAction = 'Send raw data';
  static const rawPacketAction = 'Send raw packet';
  static const controlDataAction = 'Send control data';
  static const pathHexOptionalHint = 'Path bytes in hex (empty for zero hops)';
  static const hashSizeHint = 'Hash size: 1, 2 or 3';
  static const priorityHint = 'Priority 0..255';
  static const rawPacketHint = 'Serialised MESH packet bytes in hex';
  static const controlPayloadHint =
      'Payload bytes in hex; first byte must have bit 7 set';
  static String hexByteNotHex(int byte) => 'Byte $byte is not hex';
  static String hexBytesCount(int bytes) =>
      bytes == 1 ? '1 byte' : '$bytes bytes';
  static const hexNeedWholeBytes =
      'Need whole bytes: an even number of hex digits';
  static String hexNeedExactly(int bytes, int current) =>
      'Need exactly $bytes bytes; currently $current';
  static String hexNeedAtLeast(int bytes, int current) =>
      'Need at least $bytes bytes; currently $current';
  static String hexNeedAtMost(int bytes, int current) =>
      'Need at most $bytes bytes; currently $current';
  static const hexControlFirstByteBit7 =
      'First byte must have bit 7 set (0x80–0xFF)';
  static String hexPathNotMultiple(int pathBytes, int hashSize) =>
      'Path bytes ($pathBytes) must be a multiple of the hash size ($hashSize)';
  static const selfTelemetryEmpty = 'No self telemetry arrived.';
  static const activityTitle = 'Radio activity';
  static const activityEmpty = 'No asynchronous radio events yet.';
  static const activityEmptyBody =
      'Telemetry, trace, status, raw frames and advert pushes appear here as '
      'the radio sends them.';
  static const activityRecent = 'Recent events';
  static const activityClearAction = 'Clear';
  static const contactsFullNotice =
      'The radio\'s contact list is full; a new advert was not stored.';
  static const contactDeletedNotice =
      'A contact was overwritten to make room for a new advert.';
  static String statsSeconds(int seconds) => '${seconds}s';

  // Signal info: phone↔radio BLE RSSI, radio LoRa RF stats and battery volts.
  static const signalInfoTitle = 'Signal info';
  static const signalReading = 'Reading BLE link and radio stats…';
  static const signalNoRadioTitle = 'No radio connected';
  static const signalNoRadioBody =
      'Connect a MeshCore radio over Bluetooth to read the phone-to-radio BLE '
      'link RSSI and the radio’s latest LoRa RF stats. Battery voltage is '
      'shown only while a radio is connected.';
  static const signalBleSection = 'Phone-to-radio connection';
  static const signalBleRssiRow = 'BLE link RSSI';
  static String signalBleProvenance(String time) => 'BLE only · read $time';
  static String signalRfProvenance(String time) =>
      time.isEmpty ? 'Radio-wide · last packet' : 'Radio-wide · read $time';
  static const signalBatteryProvenance = 'Radio-reported · last device info';
  static String signalCaveatsLabel(String group) => '$group caveats';
  static const signalBleRssiUnavailable = 'BLE link RSSI unavailable';
  static const signalRssiUnsupported =
      'This connection type does not report Bluetooth link RSSI.';
  static const signalRssiDisconnected =
      'No live BLE reading: the radio is disconnected.';
  static const signalRssiReadError =
      'The Bluetooth link RSSI could not be read. Refresh to try again.';
  static const signalBleScope =
      'Measures the Bluetooth connection between your phone and radio. '
      'LoRa signal readings appear separately.';
  static const signalBleBarsNote =
      'Bars are a qualitative UI scale for this dBm reading, not a calibrated '
      'link-quality score.';
  static String signalBleCapturedAt(String time) =>
      'BLE link read at $time; not continuous. Refresh to read again.';
  static String signalBleQuality(int bars) => switch (bars) {
    4 => 'Strong',
    3 => 'Good',
    2 => 'Fair',
    _ => 'Weak',
  };
  static String signalBleBarsSemantics(int bars, String quality) =>
      'Signal bars: $bars of 4, $quality';
  static const signalRfSection = 'Radio latest LoRa RF stats';
  static const signalRfUnavailable = 'Radio RF stats unavailable';
  static const signalRfReadError =
      'The radio did not return its RF stats. Refresh to try again.';
  static const signalRfScope =
      'Latest LoRa packet reported by the radio. Radio-wide only; not per '
      'contact or per hop.';
  static String signalRfCapturedAt(String time) =>
      'Stats read at $time; not continuous. Refresh to read again.';
  static const signalBatterySection = 'Radio battery';
  static const signalBatteryRow = 'Battery voltage';
  static const signalBatteryUnavailableTitle = 'Battery voltage unavailable';
  static const signalBatteryUnavailable =
      'The radio has not reported a battery voltage yet.';
  static const signalBatteryScope =
      'Latest battery voltage reported by the radio, shown in volts. The '
      'radio reports no percentage.';
  static const signalBatteryFreshness =
      'Not a live reading: refreshed when the radio connects or its settings '
      'change.';
  // LoRa nearby scan (issue #120). The 12 s window is a product decision; the
  // firmware has no completion push, so only replies inside it are answers.
  static const loraScanTitle = 'LoRa nearby scan';
  static const loraScanIntro =
      'Sends one zero-hop discovery request and listens for replies for 12 '
      'seconds. Only nodes that answer appear in Answered scan.';
  static const loraScanStart = 'Scan nearby';
  static const loraScanAgain = 'Scan again';
  static const loraScanCancel = 'Cancel scan';
  static const loraScanDisconnected = 'Connect a radio to scan nearby nodes.';
  static const loraScanConnecting = 'Connecting to the radio…';
  static const loraScanDeviceUnknown =
      'The radio has not reported its device information yet.';
  static const loraScanUnsupported =
      'Nearby scan needs a radio with firmware code 8 or newer.';
  static const loraScanScanning = 'Listening for replies…';
  static const loraScanFinished = 'Scan finished.';
  static const loraScanCancelled = 'Scan cancelled.';
  static const loraScanInterrupted = 'Scan stopped: the radio disconnected.';
  static const loraScanFailed = 'The scan could not start. Try again.';
  static const loraScanAnsweredTitle = 'Answered scan';
  static const loraScanAnsweredNote =
      'Repeaters, room servers and sensors that answered this request. Local '
      'SNR is measured by this radio; remote SNR is the answerer\'s reported '
      'SNR for the request.';
  static const loraScanAnsweredIdle =
      'Start a scan to see which nearby nodes answer.';
  static const loraScanAnsweredWaiting = 'Waiting for answers…';
  static const loraScanAnsweredCancelled =
      'No answers were received before the scan was cancelled.';
  static const loraScanAnsweredFailed =
      'No answers were received for this scan.';
  static const loraScanAnsweredEmpty =
      'No repeaters or sensors answered this scan.';
  static const loraScanRecentlyHeardTitle = 'Recently heard';
  static const loraScanRecentlyHeardNote =
      'Saved contacts and their last advert. These nodes did not necessarily '
      'answer this scan.';
  static const loraScanRecentlyHeardEmpty =
      'No saved contact has a recorded advert yet.';
  static const loraScanUnknownNode = 'Unknown node';
  static const loraScanAddContactTooltip = 'Add contact';
  static const loraScanShowOnMapTooltip = 'Show on map';
  static const loraScanPrefixOnly =
      'Prefix-only reply: not enough of the key to add this node as a contact.';
  static const loraScanDirectPath = 'Reply path: direct (0 hops)';
  static String loraScanSnr(double value) => '${value.toStringAsFixed(2)} dB';
  static String loraScanRssi(int value) => '$value dBm';
  static String loraScanHeard(String age) => 'Heard $age';
  static String loraScanPathLength(int value) => 'Reply path length $value';

  // Heard devices: local advert-observation history (docs/message-store.md).
  static const heardAction = 'Heard';
  static const heardTitle = 'Heard devices';
  static const heardScopeNote =
      'Adverts accepted while this app is connected, plus contacts the radio '
      'retained. The radio does not queue advert pushes, so this is not a '
      'complete reception history.';
  static const heardEmptyTitle = 'No heard devices yet';
  static const heardEmptyBody =
      'Adverts accepted while this app is connected to a radio appear here, '
      'along with radio contacts that carry an advert timestamp. The radio '
      'does not queue advert pushes, so earlier adverts are not recovered.';
  static const heardClearAction = 'Clear heard devices';
  static const heardClearConfirmTitle = 'Clear heard devices?';
  static const heardClearConfirmBody =
      'This deletes the heard-device history stored on this phone for this '
      'radio. Contacts, messages and settings stay. Radio-retained contacts '
      'reappear the next time the radio’s contacts are synced. This cannot be '
      'undone.';
  static const heardClearConfirmAction = 'Clear heard';
  static const heardClearDone = 'Heard devices cleared';
  static const heardAppObserved = 'Heard by this app';
  static const heardRadioRetained = 'Cached by radio';
  static const heardInContacts = 'In radio contacts';
  static const heardNotInContacts = 'Not in contacts';
  static const heardObservedByPhone = 'Observed by this phone';
  static const heardSenderClock = 'Sender clock';
  static const heardScopeCaveat = 'Not a complete reception history';
  static const heardRecordedOnPhone = 'Recorded on this phone';
  static const heardNotRecorded = 'Not recorded';
  static const heardNotAdvertised = 'Not advertised';
  static const heardRouteUnknown = 'Flood (unknown)';
  static const heardRouteDirect = 'Direct';
  static const heardUnsavedNote =
      'This node is not in your radio’s contacts. These details come from the '
      'advert this phone observed.';
  static const heardDetailsSection = 'Heard record';
  static const heardLastHeardLabel = 'Last heard';
  static const heardAdvertTimeLabel = 'Advert time (sender clock)';
  static const heardLastmodLabel = 'Radio last modified (radio clock)';
  static const heardFirstRecordedLabel = 'First recorded on this phone';
  static const heardLastObservedLabel = 'Last app observation';
  static const heardNeverObserved = 'Never';
  static const heardPositionLabel = 'Advertised position';
  static const heardContactRouteLabel = 'Contact route (outbound)';
  static const heardInboundPathLabel = 'Inbound advert path';
  static const heardInboundPathUnknown = 'Not recorded by advert pushes';
  static const heardPublicKeyCaption = 'Recorded advert identity';
  static const heardPositionCaption = 'Advertised position';
  static const heardRouteCaption = 'Radio contact table';
  static const heardCopyPubkeyAction = 'Copy public key';
  static const heardAddToContactsAction = 'Add to contacts';
  static const heardAddNeedsRadio =
      'Connect a radio to add this node to its contacts.';
  static const heardAddUnavailable =
      'This advert did not include a name and type, so it cannot be added as '
      'a contact.';
  static const heardAddFailed =
      'The radio did not confirm this contact. It was not added.';
  static const heardAdded = 'Added to contacts';
  static const heardUnavailableTitle = 'Heard record unavailable';
  static const heardUnavailableBody =
      'This heard record is no longer stored on this phone.';
  static const heardOpenContactAction = 'Open contact';
}
