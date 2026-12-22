# The chat thread

## Layout

A pushed route: no bottom navigation, back arrow, dark body. Messages are
bottom-anchored above the composer.

- **App bar** — a tonal avatar (a `#` glyph for channels, the title's initial for
  direct threads), the title, the lane as subtitle for direct threads
  (`Path: Direct`), the short `Unverified names` subtitle for channels, a
  participants action on channels and the overflow. The channel subtitle is
  deliberately short so it fits a phone app bar without an ellipsis; the full
  warning lives in Channel info. Tapping the title of a direct thread opens that
  contact's details; channel titles are not contact links. The overflow rows
  carry an icon; the destructive one is set apart by a divider and the danger
  token.
- **Day separators** — a quiet pill (`Today`, `Yesterday`, `Mon 12 Oct`) above the
  first message of each calendar day; a bare `HH:MM` where the conversation
  paused for five minutes or more within a day. These separators always stay
  visible; hiding per-bubble timestamps does not hide them.
- **Grouping** — consecutive messages from the same sender, on the same day and
  less than five minutes apart, form one group: tighter spacing, one sender
  header, joined inner corners, and the bubble "tail" only on the last bubble.
  Channel senders are compared by their *claimed* name.
- **Bubble** — own messages right-aligned in a deep shade of the active accent,
  incoming messages lightly tinted with the same accent, 20 px corners. A
  failed send turns the bubble to the danger container with the red cross.
  Incoming bubbles mirror it on the left. The delivery state stays visible
  inside the bubble: on the last line of the text when it fits, below it
  otherwise. The per-bubble `HH:MM` is hidden by default; tapping a non-failed
  bubble reveals its timestamp and hides the previously revealed one. Tapping
  a failed bubble still retries instead. Status icons and Descriptive labels
  never hide with the timestamp.
- **Channel avatars and names** — each claimed name gets a stable tone
  (`context.palette.toneFor(name)`) for its avatar and header. This tells
  names apart at a glance; it says nothing about identity. A red
  shield-with-cross sits beside the claimed name, with a tooltip and
  screen-reader label saying it is not verified, and the app bar keeps the
  short `Unverified names` subtitle.
- **Long press** — a bubble opens a compact info card that starts with the
  reaction choices and the message preview. The action row (`Copy`,
  `Reply with quote`, `Select messages`, `Star message`) stays pinned and is
  always visible; the facts below the preview scroll. Outbound messages omit
  the received-only SNR and incoming path rows. Received messages keep them,
  including `Not reported`. The card also carries `Retry sending` for a failed
  send. The card is not a full screen. Long press works before or after a
  timestamp is revealed.
- **Jump to latest** — a round button appears once the reader is scrolled more
  than 480 logical pixels above the newest message, and returns to the newest
  message when tapped.
- **Unread marker** — opening a thread with unread inbound messages shows an
  accent divider and pill (`N unread messages`) directly above the first unread
  inbound bubble. Nothing is shown when the thread had no unread messages.
  The count and the boundary message's client id are captured from the model
  before the thread is marked read. The boundary is the earliest unread inbound
  row by the store's row-id read mark, never timestamp order, so a slow peer
  clock cannot move the divider onto an already-read bubble. Messages arriving
  while the thread is open are not unread and have their own ids, so they never
  move the divider. If the boundary is older than the loaded page, the divider
  waits at the top edge as `Unread messages above` and moves to the real first
  unread message when an older page brings it in. Persisted counts and
  boundaries from `thread_state` are used on restore, so the marker survives a
  restart; once the thread is read the mark is cleared and a later restart
  shows no marker.
- **Empty state** — a large outlined speech bubble, `No messages in <title>` and
  a one-line hint.
- **Composer** — one pill contains the attachment button, message field
  (up to five lines) and send arrow. A compact UTF-8 byte count sits below
  the pill on the right. It turns warning-coloured at 40 bytes left and
  expands for warnings, multipart messages or larger text. Tap the count
  to show or hide the byte budget explanation. The composer
  owns its text controller, so typing never rebuilds the message list. Channel
  composers also offer `@` mention autocomplete (see below).

Tap the plus button in a direct or channel composer to insert a quick reply
or a template from Saved messages. The sheet has a **Quick replies** heading
and an **Edit** button that opens the quick-reply editor; cancelling or saving
returns to the composer with the unsent draft intact, and the sheet reopens
with the updated replies. You can also open the editor from Settings → App →
Quick replies to edit, add, remove or restore every default. Save replies
applies your list across chats on this phone. Quick replies are preferences
and survive clearing chat history.

Choose coordinates opens the shared map
picker, then previews the decimal degrees before insertion. Coordinates and
swipe-to-reply quotes are editable plain text. Nothing is sent automatically.
Tap the byte counter for numbering overhead and optional space savings.

Long-press a chat message to quote, copy, star or select messages. Bulk copy
and save preserve conversation order. Saved messages are private local notes
accessible from Search or the composer. Clearing all history removes them.
Complete received multipart sets can collapse inline and expand again. This
is a temporary display choice, separate from the original messages.

## Mentions — a local text convention

MeshCore has no mention field, recipient parsing or mention notification in the
firmware protocol (research #139): a group message is shared-key plaintext
`<sender_name>: <body>` whose claimed name is unverified. Meshbase therefore
implements only MeshCore Open's **client-side text convention**. Nothing about
a mention leaves the app as a mention, and no protocol claim changes.

### Composer autocomplete (channels only)

Typing `@` at the start of the composer or directly after whitespace opens a
suggestion panel for the channel composer. The token under the caret ends at
the caret. Typing a space, line break, `[` or `]`, selecting text, or typing
`@` mid-word dismisses the panel. Suggestions come from the channel's loaded
history (inbound claimed sender names, newest first) followed by local
contacts (their claimed on-air names, not app-only display aliases), matched
case-insensitively and fuzzily: prefix matches first, then substrings, then
ordered subsequences. Names are trimmed and deduplicated case-insensitively
(the recent sender wins); names containing `]` or a line break and the local
node's own name are dropped. A line break here means LF, CR, VT, FF, NEL or the
Unicode line/paragraph separators U+2028/U+2029, so a name can never become a
multiline token. At most 8 are shown; recent senders fill the list before
contacts. Matching is literal — spaces and regex characters in the query are
not pattern syntax.

Choosing one replaces only the active `@query` with the literal `@[Name] `
token and puts the caret after the trailing space, keeping any text that
followed the caret. Candidate names containing `]` or a line break were already
dropped, so the name is inserted literally with no escaping; the insertion
helper refuses such a name too. The insertion is refused whole when it would
exceed the composer's UTF-8 byte budget. The counter and suggestions both
measure the trimmed payload. An oversized suggestion shows the limit and
preserves the draft and caret. Channel messages use the same dynamic budget as any other channel
text: 160 bytes minus the radio's `"<node name>: "` prefix.

**Leading-token ambiguity:** MeshCore Open can interpret a message that begins
with `@[Name]` as reply metadata. Meshbase does not parse or send reply
metadata, and keeps the reference token exactly as inserted (including at the
start), so a leading token may be read as a reply by MeshCore Open. Put a word
before the mention when that matters.

Received messages are not highlighted as mentions: channel text is
unauthenticated, so an app-side highlight would overstate it. The convention is
local only — Meshbase never shows a mention as verified.

## Delivery state — direct messages only

| State | Inside the bubble | Meaning |
| --- | --- | --- |
| `queued` | Compact: clock. Descriptive: amber hourglass and `Queued`. In both modes `Waiting to send` appears under the bubble. | persisted, not yet accepted by the radio; it is waiting, not sent |
| `sent` | Compact: single check. Descriptive: single check and `Sent`. | the radio accepted the frame; for a direct send an ACK may still follow |
| `acknowledged` | Compact: double check. Descriptive: double check and `Acknowledged`. | the radio matched an ACK for this direct send; this is not a read receipt and is never "delivered" |
| `failed` | Compact: red cross, and `Not sent. Tap to retry.` under the bubble. Descriptive: red error icon and `Not sent`, with the same retry line. | no confirmation by the radio's timeout or a local failure: tap the bubble to retry |

Failed CLI commands offer Copy only. To rerun a command, submit it explicitly.
Retry keeps the message, increments the firmware attempt byte and sends again.
Attempts above 3 may carry at most 158 text bytes. The states are tied to what
the radio reports; the label for the last is `Acknowledged`, never "delivered".

### Delivery status display

Settings → App → Chats has one persisted **Delivery status display** preference:
`Compact` (default) or `Descriptive`. It is stored in the SQLite `meta` table
under `deliveryStatusDisplay`; a missing or unrecognised value loads as
Compact. The controller loads it at restore and attach and saves changes
through `AppModel.deliveryStatusDisplay`, and `ThreadRoute` passes it to an
open `ChatThreadPage`, so the display updates without reopening the thread.

- **Compact** keeps the existing icon-only state marks and 14 px icons; the
  queued state is the one addition: an always-visible `Waiting to send` line
  under its bubble (see below).
- **Descriptive** adds an explicit text label for every shown state — `Queued`,
  `Sent`, `Acknowledged` or `Not sent` — next to a larger, distinct 18 px state
  icon (Compact keeps the existing 14 px icons). Queued is amber with an
  hourglass; sent uses the muted metadata tone; acknowledged is white on the
  own bubble; failed is red. Every Descriptive state has a tooltip and a
  screen-reader semantics label; Compact keeps its existing tooltips (the
  failed cross has none). Channel and CLI messages use labels only for the
  local send states they actually have (queued, sent or failed); they still
  have no recipient acknowledgement, and the UI never uses "Delivered" or
  "Read".

The direct-message composer budget is **157 UTF-8 bytes**
(`maxDirectTextBytes`), not the firmware's 160-byte air limit. A received V3
plain direct message is pushed to the phone as a 16-byte header plus the text;
the ESP32 companion caps its BLE MTU at the 176-byte frame limit, leaving 173
bytes per ATT notification after the 3-byte ATT header. `173 - 16 = 157`.
Sending a full 160-byte direct message is accepted by the radio and reaches
the recipient radio, but its phone notification is truncated by the last
**3 bytes** (for example, a trailing `ygn` disappears, or a cut emoji leaves a
replacement glyph). The official client's 150-byte composer counter stays
below this ceiling. Channel messages keep their separate budget: 160 bytes
minus the radio's `"<node name>: "` prefix, because the firmware itself inserts
that prefix and the channel receive frame header is smaller (12 bytes).

A message composed while the radio is away is stored as `queued` and sent by
the controller after the next successful connect; a `sent` message is never
replayed.

Queued outbound messages are marked as waiting, never as sent or acknowledged:
in both Compact and Descriptive an always-visible warning-coloured `Waiting to
send` line sits under the bubble, with the screen-reader label `Queued —
waiting to send` (Compact) or the Descriptive state semantics. While the radio
is disconnected the thread banner also counts them (`N messages are waiting to
send.`). The line and banner disappear when the radio accepts the frame and the
state becomes `sent`. Receiving the radio's `SENT` response is the only thing
that does this; it is not a recipient ACK. Only a matching direct
`SEND_CONFIRMED` can move a direct message to `acknowledged`, and channel/CLI
messages never become acknowledged.

Channel bubbles never show a per-recipient tick: the host protocol's channel
message carries a channel index and no sender identity, so a tick would claim
exactly what the protocol cannot prove. The app bar therefore carries the short
`Unverified names` subtitle, and the full sentence — "Names in channels are
claimed, not verified." — lives in Channel info.

Outbound channel messages still show the local radio send state (queued, sent
or failed). Because a channel send has no acknowledgement, a disconnect must
not turn a `sent` channel message into failed; only an unconfirmed direct
message is failed when its link drops.

When a channel message claims a node name that matches exactly one stored
contact's last advert node name, the bubble and preview show that contact's
local name when set, otherwise its (possibly edited) contact name. A manual
contact-table rename does not break the match because the advert name is kept
separately. The claim is still unverified — no public key or signature crosses
the channel — so the bubble keeps the red claimed-name shield.

The shield is an icon, not an inline word: it has the tooltip `Claimed sender
name — not verified` and the screen-reader label `Claimed sender name, not
verified`. It is drawn in the danger token, never green. Direct messages carry
no verification badge at all: the companion protocol exposes no signature or
other proof of a verified sender, so absence of a shield on a direct bubble is
not a claim that the direct sender is verified. The channel info sheet
explains both the channel shield and why direct messages have no badge.

Signed direct messages (`TXT_TYPE_SIGNED_PLAIN`) show the 4-byte claimed sender
prefix above the bubble. That field is what the host frame carries; no signature
is exposed to the host, so the label says `Sender prefix`, not "verified".

## Message details card

Long-pressing a bubble, in either display mode, opens the same compact info
card. It shows only what the app actually has; any absent field reads **Not
reported** instead of a zero or a plausible default.

- **Time and status** — the stored time (`Today · HH:MM` style) and status
  label, plus the provenance of that status: queued means waiting for the
  radio, sent means the radio accepted the frame, acknowledged means the radio
  matched an ACK for a direct send, and failed means no confirmation by the
  radio's timeout or a local failure. Channel and CLI status is only the local
  send state and never a recipient ACK; "Delivered" and "Read" are never used.
- **Attempt** — the total number of tries in words (`Tried once`,
  `Tried 3 times`). The firmware attempt byte is zero-based and increments on
  retry, so the card shows the stored value plus one.
- **Sender context** — a channel message shows its claimed sender name exactly
  as received and labels it with the red claimed-sender shield (an unclaimed
  name is Not reported). An outbound channel message shows "You (this radio)".
  A direct thread shows `From <title>` or `To <title>`; a signed direct message
  also shows its four-byte claimed sender prefix and notes that no signature
  is exposed.
- **Received SNR** — shown only for a received message, when the received
  frame carried it, formatted in dB and labelled as measured by this radio.
  Legacy or missing received values show Not reported; outbound messages omit
  the row. Nothing is derived from BLE RSSI or a contact summary.
- **Incoming path metadata** — shown only on received messages for a valid
  encoded receive path byte. The low six bits are the hop count and the top
  two bits plus one are the hash size (`src/Packet.cpp:13-17`,
  `src/MeshCore.h:22` at `companion-v1.19.0`). The value shows hops, hash size
  and the encoded byte; this is metadata about the flooded packet, not the
  contact's outbound route and not the path bytes (which the host frame does
  not carry). The firmware's direct-route value is shown as `Direct route`;
  outbound messages omit the row.
- **ACK trip time** — radio-reported milliseconds from `SEND_CONFIRMED` only
  for a direct message whose ACK matched. It is never shown for queued, sent
  or failed messages, never for a channel or CLI message, and never inferred
  from the local clock. An older acknowledged row without the field says Not
  reported.
- **Copy and retry** — `Copy` copies the message text; a failed message also
  offers `Retry sending`. Tapping a failed bubble still retries directly;
  tapping any other bubble reveals that bubble's time. A received contact card
  keeps its add-contact action on tap and also reveals the bubble's time.

## Menus and sub-screens

- **Channel overflow** — Channel info · Path hash size · Region scope · Share my
  LoRa contact · Signed messages · Mute conversation (or Unmute conversation
  when muted) · Clear all messages. The mute row still switches between the All
  and Muted notification modes.
- **Direct overflow** — Mute conversation (or Unmute conversation when muted)
  first, then Request telemetry · Set path · Reset outgoing path · Path hash
  size · Flood scope. Muting is a thread preference and never claims anything
  about sender identity.
- **Channel info** — name, slot, on-air hash, the 16-byte PSK read back from the
  radio, the current path hash mode, the full `Names in channels are claimed,
  not verified.` warning, sender-name notes (the red shield-with-cross is a
  claimed channel name, not a verified identity, and direct messages have no
  verification badge because the companion protocol exposes no signature or
  other proof), and the local **Channel notifications** choices: All messages
  (default), Mentions only or Muted. Plus `Remove channel`. Removal sends the
  documented empty-name/zero-key `CMD_SET_CHANNEL`.
- **Participants** — the claimed names seen in this device's history for the
  channel, the count, and the note that names are claimed, not verified. The
  host protocol has no participant list; nothing is requested from the radio.
- **Path hash size** — reads the global `path_hash_mode` from `DEVICE_INFO` and
  writes it with `CMD_SET_PATH_HASH_MODE` (1, 2 or 3 bytes).
- **Region/flood scope** — shows the persisted default scope and offers the
  session-only overrides: use the default, send unscoped, or set a 16-byte
  session key (`CMD_SET_FLOOD_SCOPE_KEY`). The default itself is edited in
  Settings → MeshCore → Manage → Radio settings.
- **Share my LoRa contact** — confirms, then posts the documented
  `meshcore://contact/add?…` link as a plain channel message (no advert). A
  valid contact link renders as a contact card; tapping a received card reveals
  its bubble timestamp and offers to add that radio after a confirmation
  because channel messages are unauthenticated.
- **Signed messages** — explains that the companion protocol can receive but
  not send `TXT_TYPE_SIGNED_PLAIN`, so there is no switch to fake one.
- **Request telemetry / Set path / Reset outgoing path** — run against the
  contact; telemetry is decoded from CayenneLPP and path editing uses the full
  contact frame.

## Top-bar advert actions

The Chats and Contacts tabs expose the same overflow menu:

- **Advert to nearby radios** (subtitle `Zero hop`) — `CMD_SEND_SELF_ADVERT`
  with no flood byte.
- **Advert through the mesh** (subtitle `Flood`) — `CMD_SEND_SELF_ADVERT` with
  the flood byte.
- **Copy my contact link** — copies the documented
  `meshcore://contact/add?…` link for this radio; nothing is sent over the
  radio.

Both advert rows show a success banner naming the mode and stating whether
repeaters will retransmit it. The clipboard row leaves the radio and mesh
untouched and shows `Success / Copied to Clipboard`.

## Notifications

A direct thread notifies unless it is muted. A channel has one local
notification mode, set in **Channel info**: **All messages** (default),
**Mentions only** or **Muted**. It is persisted with the existing thread mute
seam (`mutedThreads`, plus the local `mentionsOnlyThreads` list; see
[message-store.md](message-store.md)) and is never sent to the radio. The
channel overflow `Mute conversation` / `Unmute conversation` action still
switches between All and Muted; unmuting always returns to All and clears any
stale Mentions only flag. Both preference rows are replaced in one SQLite
transaction, so an interrupted save cannot leave a channel both muted and
mentions-only.

**Mentions only** checks the untrusted channel message body after the
firmware's `"<claimed name>: "` prefix is split off (never the claimed sender
name) against the local radio node name. It matches the literal `@[name]`
anywhere, or plain `@name` only when the characters immediately before the `@`
and after the name are not a Unicode letter, digit or underscore. Matching is
case-insensitive, names with spaces or regex characters are literal, and a
missing or empty local node name never matches. This is a local, approximate
text match: channel names and text are unauthenticated, so it is spoofable and
is not proof that someone addressed this radio. It changes only whether the
notification is shown; unread counts and the unread divider are unchanged, and
received mentions are not highlighted in bubbles. No protocol or wire behavior
changes.

A thread that is on screen suppresses its notification and unread count only
while the app is resumed in the foreground. Backgrounding the app sends
notifications for every incoming conversation, including the thread that was
open; returning to that thread marks it read and removes its notification. The
unread divider comes from the captured opening snapshot, so it stays in place
while new messages arrive at the bottom of an open thread.

## Remote CLI transcript

Repeaters, sensors and room servers do not take plain chat. Their contact page
opens a separate **CLI transcript** (`cli:<contact id>` thread):

- commands go out as `TXT_TYPE_CLI_COMMAND` (3), replies arrive as
  `TXT_TYPE_CLI_DATA` (1) and are kept out of the plain chat thread;
- the composer is enabled only while the link is up and this session has logged
  in to the node; the app-bar login action and the contact page's login action
  use the same password dialog, including the `Remember password` switch;
- every command and reply is persisted like any other message;
- the transcript is monospace, with the sent command prefixed `>`.

## Chat text size

Settings → App → Chats offers four presets for the message body inside chat
bubbles: Small, Default, Large and Extra large. They scale the theme's
`bodyMedium` font size to 85%, 100%, 115% and 130% (12.75, 15, 17.25 and
19.5 px in the shipped dark theme); Default keeps the existing 15 px body. The
same style feeds the bubble's `Text` and its wrapping `TextPainter`, so line
breaks, bubble width and the inline-or-below placement of delivery state and
(when revealed) time follow the chosen size. The whole bubble remains the hit
target.

Only message body text changes: direct, channel and CLI bubbles, including the
body line inside a contact-card bubble. Sender names and the claimed-sender
shield, timestamps, delivery icons, day separators, the composer, app bars,
chat-list and search previews keep their theme sizes. The system text scaler
still applies on top. Remote CLI terminal transcripts use terminal entries
rather than chat bubbles and keep their monospace size.

The choice persists in the SQLite `meta` table under `chatTextSize` (`small`,
`default`, `large` or `extraLarge`). Missing or unrecognised values load as
Default. The controller restores the value at launch or attach and saves each
change through `AppModel.chatTextSize`; an open `ThreadRoute` listens to the
model and updates without reopening.

## Design notes

- The short channel warning subtitle, the full warning in Channel info, and the
  red claimed-name shield exist because the protocol cannot authenticate a
  channel sender and a long app-bar line truncates on a phone. A direct bubble
  never shows a verification badge because the protocol exposes no signature or
  verified proof to show.
- The unread divider is derived from the persisted read mark and its earliest
  unread inbound row id, not from timestamp display order; it never guesses a
  read position or keeps a stale count when none was persisted.
- The UTF-8 byte counter previews automatic splitting for long direct and
  channel texts. Send queues all numbered parts together or leaves the draft
  intact. A notice confirms the split. Each part uses ordinary chat text
  with the upstream `[1/3] ` convention and has independent delivery and
  retry state. Recipients see the numbered parts on any client. Commands
  stay single-frame and over-limit commands remain blocked.
- **Read together** appears on the last part of a complete, adjacent sequence
  of received plain text with matching sender details and short time gaps.
  Readers can select or copy the combined text. There is no multipart ID,
  so this is a display hint only. The original messages stay separate and
  channel names remain unverified.
- Colour comes from theme tokens (`context.palette.ownBubble` etc.), which
  resolve to the active light or dark palette; never raw literals.

## Implementation

`lib/features/chats/chat_thread_page.dart` implements the thread and
`thread_route.dart` owns the overflow actions; `cli_transcript_page.dart` is the
remote console. The local mention grammar, ranking and insertion live in
`lib/core/mention_autocomplete.dart` (`test/mention_autocomplete_test.dart` for
trigger/dismissal/ranking/dedupe/self-exclusion/byte budget and
`test/mention_composer_test.dart` for the composer widget). The channel
notification mode and the mentions-only body matcher live in
`lib/core/channel_notifications.dart` (`test/mention_detection_test.dart`), with
per-channel mode persistence and Channel info widget coverage in
`test/channel_notifications_test.dart` and routing in
`test/notifications_test.dart`. Widget tests live in `test/chat_thread_test.dart`,
`test/thread_menu_test.dart`, `test/cli_transcript_test.dart` and
`test/chat_text_size_test.dart` (`test/delivery_status_display_test.dart` for
the preference and icons, `test/message_details_test.dart` for the long-press
info card, `test/queued_waiting_test.dart` for the waiting state and
`test/unread_marker_test.dart` for the unread snapshot, out-of-order sender
clock, loaded-page edge, restart and jump-to-latest, and
`test/chat_light_theme_test.dart` for light palette coverage): channel
warning/sender names/no ticks, direct lane
+ delivery states, failed-tap retry, byte counter and oversize block, the
per-conversation placeholder, empty state by name, disconnected bar, overflow
menus, sender grouping, day separators, timestamp hide/reveal (including
failed-tap retry and status marks), long-press actions, participants, signed
sender prefix, CLI routing and chat text size rendering, measurement, hit
targets and live updates.
Shared pieces (`MeshAvatar`, `StatusBanner`, `EmptyState`) live in
`lib/app/widgets/mesh_widgets.dart`; day and list time formats in
`lib/core/chat_message.dart` (`test/time_format_test.dart`).

## Open questions

1. Whether a later firmware exposes a participant list or signed-send command;
   the UI does not invent either.
2. What the location-pin composer action will map to once the protocol carries
   a location message.

### Back-to-back sends

The composer accepts a fresh draft while a previous save is pending.
Messages and multipart batches enter the local store in submission order.
The chat outbox waits for each radio response before dispatching the next
frame. Identical text for the same thread in one Unix second waits for the
next second so that distinct submissions retain different wire timestamps.

The companion's eight direct ACK slots advance in a ring. Before reuse,
the outbox waits for the specific slot's ACK or radio-provided timeout. A
zero estimate has no invented deadline. Disconnect resets the window and
queued messages resume on reconnect. Unrelated radio requests can still run.

## Organizing chats and searching history

Hold a conversation or tap its avatar to pin or archive a thread, or leave an unread
reminder for an already-read chat. Opening it clears the reminder. Real
unread counts and read positions stay independent. Expand Archived to
restore a chat using the same menu. Long-press on a message for Star.
Each chat row puts its title, favourite star and timestamp on the title line
(the title wraps to two lines); the preview uses the full subtitle width.
Search can display starred messages alone or filter by local calendar day
and exact claimed channel sender name. Search in chat scopes results to the
current conversation. Selecting a result opens the surrounding history.
Clearing history removes the corresponding bookmarks and organization.

## Submission evidence

A submission in progress is recorded before the radio write. After process
death it becomes Unconfirmed, as do timed-out direct sends. A late matching
ACK can still confirm an attempt. Failed locally means a known preflight
failure and Rejected requires an explicit error code from the radio. The
legacy No ACK value remains readable. Cancelled and Expired refer to unsent
work only. Channel and CLI messages never require a recipient ACK.

Only a direct send explicitly refused with TABLE_FULL gets automatic retries.
Meshbase waits one second, then two seconds and stops after two resubmissions.
The delay is a client policy. Uncertain sends require explicit confirmation
because a second copy might arrive. The wire attempt counter is one byte.

## Outbox

Tap the Outbox icon in Chats or use View in outbox from a pending message's details.
Pending, uncertain and failed items from loaded conversations appear with
queue positions and per-part status. A multipart batch has one local ID prefix
and a separate ID per part. Moving a part to the front moves its waiting
siblings too. Cancelling a part never recalls a submitted frame. Pausing
affects chat sends, while CLI commands continue to use their foreground link.

Pause, ordering and optional 15-minute or one-hour expiry deadlines persist
in SQLite metadata. Expiry is checked on restore, while viewing the outbox,
and before submission, including after a busy delay. No airtime or queue
time is invented. A full ACK window explains why the next DM must wait.
After repeated direct failures, route discovery is available on request.

## Radio reactions

Long-press an incoming plain direct or channel message to choose a reaction.
The first send explains airtime and compatibility. The existing outbox accepts
a normal text message without touching the composer draft. Queued or failed
reactions stay visible with delivery controls. Once sent, the reaction becomes
a chip beneath the target. Tap to inspect the actors. Channel identities are
only claimed names and can be spoofed. Same-name reactions can collapse.

[MeshCore One](https://github.com/Avi0n/MeshCoreOne/blob/main/docs/Reactions.md)
defines the outgoing format and legacy incoming order. Meshbase also recognizes
[MeshCore Open](https://github.com/zjs81/meshcore-open/blob/dev/lib/helpers/reaction_helper.dart)
short tokens. The Android VM supplies the native Open string hash. No new
firmware commands or automatic replies. Other clients may show ordinary text.

Thread rendering associates reactions only when a unique target is loaded.
Unmatched reactions show a standalone summary until more history arrives.
The original body remains available in message details. Notifications and
unread counts still follow ordinary messages. Sender timestamps are saved
separately from queue time in schema 10. Older history and backup restores
fall back to the stored message time. A retry changes the last wire timestamp,
and renaming a local channel sender or identical same-second messages can
prevent matching. No room, CLI or binary reaction sending.

## Unread inbox

Tap Unread in Chats to show conversations with unread messages or a manual
reminder. The number counts conversations; when none are waiting the filter
reads just `Unread` and stays available. Archived matches expand in place and
stay archived. Pinned conversations appear once.
Opening a conversation uses its normal unread divider. Return to the filter
to continue reading or use Show all chats after the last conversation.

## Shortcuts and local controls

An exact, unique hashtag matching another joined channel opens that thread
from a chip. Unknown names never create a channel. Tap a coordinate chip to
open a temporary map pin. This respects the selected source and leaves the
saved camera alone. Live maps can request tiles for the area after the tap.

Use the composer plus button to share a public contact card. Search by name
or key, then confirm the radio name, type, public key and recipient. The
separate message must fit in one frame. It leaves drafts and local aliases
alone. A changed destination invalidates confirmation.

Settings → App offers keyboard focus and capitalization preferences.
Long-press a text message for its UTF-8 byte count and, when recorded, the
phone receipt time. Channel settings groups local alerts, retention and a
shortcut to global filters. It works offline without fetching a channel key.

### Removing your reaction

Long-press the original message and pick your highlighted reaction again,
or tap the badge and choose **Remove my reaction**. If the reaction is
queued, Meshbase cancels it locally. After transmission it asks before
sending another ordinary message. Older and other clients can keep the
reaction and display the removal as text. Delivery is not guaranteed.

The Meshbase-only text convention is `mb:undo:<token>`, where the token
uses the MC1 calculation on the reaction text and its actual sender timestamp,
not on the original chat message. Matching requires the same conversation,
direction and (for incoming channel traffic) claimed name. Claimed names
can be spoofed. Matching controls are folded into the thread like reactions,
without erasing stored traffic. Duplicate controls are idempotent and
out-of-order controls apply when the reaction loads. A new reaction with a
different packet timestamp gets a different token and remains visible.
