# The chat thread

## Layout

A pushed route: no bottom navigation, back arrow, dark body. Messages are
bottom-anchored above the composer.

- **App bar** — channel thread: a circular speech-bubble avatar, the channel
  title, no subtitle, a participants action and the overflow. Direct thread: no
  avatar, the contact title with the lane as subtitle (`Path: Direct`), overflow
  only.
- **Bubble** — own messages right-aligned in blue (`#0C449E`), 22 px corners
  with 6 px on the bubble's "tail" corner; incoming bubbles mirror it on the
  left. The metadata row lives **inside** the bubble at the bottom right:
  delivery state and `HH:MM`.
- **Empty state** — a large outlined speech bubble and the title in words:
  `No messages in <title>`.
- **Composer** — a pill field (raised surface, radius 24) with the placeholder
  `Message <title>...` and a separate circular send button. Disabled until there
  is text; the field keeps its text after a failed send.

A location-pin glyph in the composer is deferred until the protocol action
behind it is confirmed (AGENTS.md, "Evidence, not assumption").

## Delivery state — direct messages only

| State | Inside the bubble | Meaning |
| --- | --- | --- |
| `queued` | clock | persisted, not yet accepted by the radio |
| `sent` | single check | the radio accepted the frame |
| `acknowledged` | double check | the radio confirmed delivery |
| `failed` | red cross | no confirmation: tap the bubble to retry |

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
per-conversation placeholder, empty state by name, disconnected bar, and the
overflow menus per thread kind.

## Open questions

1. Whether the channel message text arrives with the sender name already
   prefixed — verify against firmware before rendering `senderName`.
2. What the location-pin composer action does.
