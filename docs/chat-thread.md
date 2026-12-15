# The chat thread

## Layout

A pushed route: no bottom navigation, back arrow, dark body. Messages are
bottom-anchored above the composer.

- **App bar** — a tonal avatar (a `#` glyph for channels, the title's initial for
  direct threads), the title, the lane as subtitle for direct threads
  (`Path: Direct`), a participants action on channels and the overflow. The
  overflow rows carry an icon; the destructive one is set apart by a divider and
  the danger token.
- **Day separators** — a quiet pill (`Today`, `Yesterday`, `Mon 12 Oct`) above the
  first message of each calendar day; a bare `HH:MM` where the conversation
  paused for five minutes or more within a day.
- **Grouping** — consecutive messages from the same sender, on the same day and
  less than five minutes apart, form one group: tighter spacing, one sender
  header, joined inner corners, and the bubble "tail" only on the last bubble.
  Channel senders are compared by their *claimed* name.
- **Bubble** — own messages right-aligned in blue (`#0C449E`), 20 px corners; a
  failed send turns the bubble to the danger container with the red cross.
  Incoming bubbles mirror it on the left. The metadata (delivery state and
  `HH:MM`) lives **inside** the bubble: on the last line of the text when it
  fits, below it otherwise.
- **Channel avatars and names** — each claimed name gets a stable tone
  (`MeshbaseTone.of(name)`) for its avatar and header. This tells names apart
  at a glance; it says nothing about identity, and the unverified-names banner
  stays on screen.
- **Long press** — a bubble opens a sheet with the message, its time and (direct
  messages) delivery state, `Copy` and, for a failed send, `Retry sending`.
- **Jump to latest** — a round button appears once the reader has scrolled well
  above the newest message.
- **Empty state** — a large outlined speech bubble, `No messages in <title>` and
  a one-line hint.
- **Composer** — a pill field (raised surface, radius 24, up to five lines) with
  the placeholder `Message <title>...` and a separate round send button in the
  accent colour. Disabled until there is text. The byte counter fades in as soon
  as there is text and turns warning-coloured at 40 bytes left. The composer
  owns its text controller, so typing never rebuilds the message list.

A location-pin glyph in the composer is deferred until the protocol action
behind it is confirmed (AGENTS.md, "Evidence, not assumption").

## Delivery state — direct messages only

| State | Inside the bubble | Meaning |
| --- | --- | --- |
| `queued` | clock | persisted, not yet accepted by the radio |
| `sent` | single check | the radio accepted the frame |
| `acknowledged` | double check | the radio confirmed delivery |
| `failed` | red cross, and `Not sent. Tap to retry.` under the bubble | no confirmation: tap the bubble to retry |

The states are tied to what the radio reports; the label for the last is
`Acknowledged`, never "delivered".

Channel bubbles never show a per-recipient tick: the host protocol's channel
message carries a channel index and no sender identity, so a tick would claim
exactly what the protocol cannot prove. The thread carries one honest line —
"Names in channels are claimed, not verified." — instead.

## Menus and sub-screens

- **Channel overflow** — Channel info · Path hash size · Region scope · Share my
  LoRa contact · Signed messages · Clear all messages.
- **Direct overflow** — Request telemetry · Set path · Reset outgoing path · Path
  hash size · Fix flood mode.
- **Channel info** — hero avatar and name, a short description, then Linking
  (LoRa, Internet `Not available on this channel`), Signed messages (`Sign my
  messages` / `Only messages from my contacts`), Notifications (mute / on), This
  channel (Nickname, Key, Path hash size, Region scope, Share my LoRa contact,
  Clear messages) and Actions (Remove channel), destructive rows in the danger
  token.
- **Participants** — `#<name>` with `Channel Hash: <byte>` and the participant
  count; empty state `No participants found`; no composer.

## Design notes

- The channel warning line exists because the protocol cannot authenticate a
  sender.
- A live UTF-8 **byte counter** (`N bytes left`) turns into the explicit error at
  zero: the firmware limit is 160 bytes and an emoji is four of them. An
  over-limit message is not silently split.
- Colour comes from theme tokens (`MeshbaseColors.ownBubble` etc.), never raw
  literals.

## Implementation

`lib/features/chats/chat_thread_page.dart` implements the thread against an
in-memory `ChatMessageView` model, with widget tests in
`test/chat_thread_test.dart`: channel warning/sender names/no ticks, direct
lane + delivery states, failed-tap retry, byte counter and oversize block, the
per-conversation placeholder, empty state by name, disconnected bar, the
overflow menus per thread kind, sender grouping, day separators and the
long-press actions. Shared pieces (`MeshAvatar`, `StatusBanner`, `EmptyState`)
live in `lib/app/widgets/mesh_widgets.dart`; day and list time formats in
`lib/core/chat_message.dart` (`test/time_format_test.dart`).

## Open questions

1. Whether the channel message text arrives with the sender name already
   prefixed — verify against firmware before rendering `senderName`.
2. What the location-pin composer action does.
