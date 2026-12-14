# The chat thread

The MeshOS captures never open a conversation: there are no bubbles, no
composer, no delivery ticks and no channel-versus-direct layout to copy. This is
the design for that screen in Meshbase, in the dark-only theme of ADR-0002.

## Layout

```text
┌────────────────────────────────────┐
│ ←  # public            ⋮           │  app bar: name, overflow
│    Names in channels are claimed,  │  channel only: one warning line
│    not verified.                   │
├────────────────────────────────────┤
│                                    │
│              hi there   14:02  ✓✓  │  own message, right, status ticks
│                                    │
│  anna                   14:03      │  channel only: sender name above
│  ┌──────────────┐                  │
│  │ hello mesh   │                  │  claimed, no tick
│  └──────────────┘                  │
│                                    │
│        14:05                       │  date/time divider on gaps > 5 min
├────────────────────────────────────┤
│ [ Message                        ] │  composer, multiline
│ 160 bytes left              [ ➤ ]  │  live UTF-8 byte counter
└────────────────────────────────────┘
```

- **Direction carries meaning**: own messages right, everyone else's left. No
  avatar in a direct thread; the contact's name is in the app bar.
- **Channel threads name the sender** above each bubble and never show a
  delivery tick — a group message has no per-recipient acknowledgement, so a
  tick would be a lie.
- **The app bar carries a one-line honesty note** in channel threads: names are
  claimed, not verified. It is not a modal, not something to dismiss.
- **Time** appears on the last bubble of a group; a gap over five minutes gets a
  centred divider. Timestamps come from the radio when it gives one and from the
  app clock otherwise (see `docs/message-store.md`).

## Delivery state, direct messages only

| State | Icon | Meaning |
| --- | --- | --- |
| `queued` | clock | persisted, not yet accepted by the radio |
| `sent` | single check | the radio accepted the frame |
| `acknowledged` | double check | the radio confirmed delivery |
| `failed` | error, in the danger token | no confirmation: tap the bubble to retry |

The icon is a status *the radio reported*, never an estimate. `Acknowledged` is
the label; "delivered" would claim more than the protocol proves. A failed
message stays in place and is retried by tapping it.

## Composer

- Multiline field, send button disabled while empty or over the limit.
- The counter is in **UTF-8 bytes**, not characters: the firmware limit is
  `MAX_TEXT_LEN` = 160 bytes and an emoji is four of them. It shows "N bytes
  left" and the send button disables at zero.
- A message over the limit is not silently split. Splitting would turn one
  message into two on the air; instead the composer refuses to send and says
  why.
- The field keeps its text after a failed send so nothing typed is lost.

## Empty and error states

- Empty thread: "No messages yet" with a line saying history lives on this
  device.
- Radio disconnected: a thin non-blocking bar under the app bar — "Radio not
  connected; messages will queue" — and the composer stays enabled so a message
  can be written now and sent on reconnect.
- Catching up after connect: "Catching up…" above the list, no percentage.

## Prototype

`lib/features/chats/chat_thread_page.dart` implements this layout against an
in-memory `ChatMessageView` model, with widget tests in
`test/chat_thread_test.dart` covering: channel warning + sender names + no
ticks, direct-message ticks, failed send retried by tap, the byte counter
disabling send, and the empty state. The model is deliberately not the SQLite
row type — the UI depends on what a thread shows, not on the store's columns.
