# The chat thread

Grounded in the `chat threads.mp4` capture of the reference app
(`_research/meshos-frames/INDEX-chat-threads.md`), which shows: an empty
`Public Chat`, the chat list, a direct thread with one failed message, the
`#Public` participants screen, `Channel info`, and the channel overflow menu.

**What the capture never shows** — and so what remains our design, not a copy:
an incoming bubble, any channel message, sender names or avatars in a thread,
message grouping or date dividers, delivered ticks, max bubble width (only a
single short bubble), long-press message actions, an unread divider, or a
confirmation dialog. Those are flagged in the index and it applies here.

## Layout

A pushed route: no bottom navigation, back arrow, dark body. Messages are
bottom-anchored above the composer.

- **App bar** — channel thread: a circular speech-bubble avatar, the channel
  title, no subtitle, a participants action and the overflow. Direct thread: no
  avatar, the contact title with the lane as subtitle (`Path: Direct`), overflow
  only.
- **Bubble** — own messages right-aligned in the reference's blue (`#0C449E`),
  22 px corners with 6 px on the bubble's "tail" corner; incoming bubbles mirror
  it on the left. The metadata row lives **inside** the bubble at the bottom
  right: delivery state and `HH:MM`.
- **Empty state** — a large outlined speech bubble and the title in words:
  `No messages in <title>`.
- **Composer** — a pill field (raised surface, radius 24) with the placeholder
  `Message <title>...` and a separate circular send button. Disabled until there
  is text; the field keeps its text after a failed send.

The reference puts a location-pin glyph inside the field. We omit it until the
protocol action behind it is confirmed (AGENTS.md, "Evidence, not assumption").

## Delivery state — direct messages only

| State | Inside the bubble | Meaning |
| --- | --- | --- |
| `queued` | clock | persisted, not yet accepted by the radio |
| `sent` | single check | the radio accepted the frame |
| `acknowledged` | double check | the radio confirmed delivery |
| `failed` | red cross | no confirmation: tap the bubble to retry |

The reference only ever shows the failed state (a red `✕` before the time). The
other three are our addition, and they are tied to what the radio reports — the
label for the last is `Acknowledged`, never "delivered".

Channel bubbles never show a per-recipient tick: the host protocol's channel
message carries a channel index and no sender identity, so a tick would claim
exactly what the protocol cannot prove. The thread carries one honest line —
"Names in channels are claimed, not verified." — instead.

## What follows the capture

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

The reference's Airlink rows (`AirLink` linking, `Share my AirLink contact`) are
deliberately absent — Meshbase does not implement or mention Airlink.

## Improvements over the reference

- The channel warning line, because the protocol cannot authenticate a sender.
- A live UTF-8 **byte counter** (`N bytes left`), turning into the explicit error
  at zero: the firmware limit is 160 bytes and an emoji is four of them. An
  over-limit message is not silently split.
- The `queued → sent → acknowledged` states and a tap-to-retry failure.
- Colour comes from the theme tokens (`MeshbaseColors.ownBubble` etc.) rather
  than raw literals.

## Prototype

`lib/features/chats/chat_thread_page.dart` implements the thread against an
in-memory `ChatMessageView` model, with widget tests in
`test/chat_thread_test.dart`: channel warning/sender names/no ticks, direct
lane + delivery states, failed-tap retry, byte counter and oversize block, the
per-conversation placeholder, empty state by name, disconnected bar, and the
overflow menus per thread kind.

## Open questions

1. Whether the channel message text arrives with the sender name already
   prefixed (the reference shows a participants screen, so some name exists) —
   verify against firmware before rendering `senderName`.
2. What the location-pin composer action does.
3. Bubble rendering for incoming messages, which the capture never shows.
