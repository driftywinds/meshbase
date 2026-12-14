# Hardware verification playbook — two Heltec V3 radios

The protocol package is proven on golden bytes; this playbook proves the link.
It is what ticket #8 asks for: a checklist of observations on real hardware, and
the captures that turn into fake-transport fixtures. Nothing here is a guess:
every step either confirms a documented behaviour or settles an open question.

## Prerequisites

- **Two Heltec V3 radios flashed with BLE *companion* firmware.** Repeater
  firmware has no Bluetooth companion interface at all (`docs/faq.md` 6.4), so
  the app cannot connect to it. Flash at flasher.meshcore.io if in doubt.
- A phone with Bluetooth; the app build from the latest prerelease.
- **Keep the radios close to the phone.** The Heltec V3 has a very small coil
  antenna with Bluetooth range of only a few feet (`docs/faq.md` 6.6).
- The default BLE pairing PIN is `123456` (`docs/faq.md` 6.5) unless changed on
  the radio; it is also reported in `PACKET_DEVICE_INFO` bytes 4–7.

## Checklist

Record **Pass/Fail + the raw frame hex** for each step; the hex becomes a golden
vector in `packages/meshcore_protocol/test/vectors/`.

1. **Scan** — both radios appear advertising service
   `6E400001-B5A3-F393-E0A9-E50E24DCCA9E` (name usually contains "MeshCore").
2. **Connect** — service discovered, RX `…0002…` and TX `…0003…` found,
   notifications enabled on TX. *Record the negotiated MTU.*
3. **Initial sequence** — `APP_START` (0x01), `DEVICE_QUERY` (0x16 0x03),
   `SET_DEVICE_TIME` (0x06), `GET_CONTACTS` (0x04), `GET_CHANNEL` (0x1F) for
   each slot, `SYNC_NEXT_MESSAGE` (0x0A) until `PACKET_NO_MORE_MSGS` (0x0A in
   the payload type). *Record the full `PACKET_DEVICE_INFO` hex.* Check: channel
   count matches the radio's actual setting (1, 8 or 40), contact cap is the
   wire byte × 2.
4. **Direct message A → B** — send from one radio to a contact. *Record the
   response to the send and the timing/hex of the acknowledgement push
   (`PACKET_ACK`, 0x82?)*. Confirm what the app shows as `sent` vs
   `acknowledged`.
5. **Channel message** — send to a channel from A. *Record the response code*
   (doc says `PACKET_MSG_SENT`, 0x06) and whether any push follows. Confirm
   whether a channel send ever gets an acknowledgement (open question).
6. **Queue drain and reconnect** — with B out of range, send A → B. Bring B back
   and connect: *record every `SYNC_NEXT_MESSAGE` reply including the final
   `0x0A`*. Confirm the drained message frame layout: does the channel message
   text include the sender name prefix? Does a contact message carry the 6-byte
   prefix as the doc says?
7. **Sender identity in channels** — confirm what arrives in the text of a
   channel message (the doc's channel receive frame has no sender field). This
   settles how the app may show a sender name.
8. **Idle disconnect** — leave the link idle and record when it drops and what
   the reconnect backoff does. Confirm the connection survives a short drop.
9. **MTU edge** — if the negotiation gives less than 176, record the largest
   write the radio accepts and whether a long `SET_CHANNEL` (50 bytes) still
   succeeds.
10. **Time** — compare `GET_DEVICE_TIME` with the phone clock after setting it;
    record whether message timestamps are the sender's or receiver's clock.

## What settles what

| Observation | Question it settles |
| --- | --- |
| Step 5 response and pushes | Do group sends have an acknowledgement path? |
| Step 6 drained frame hex | Does a channel message carry a sender prefix? |
| Step 2 MTU and step 9 | Is 176 reachable at the negotiated MTU on this hardware? |
| Step 10 timestamp comparison | Whose clock is on `sent_at`? |

## Turning captures into fixtures

A fixture is one JSON file per captured frame:

```json
{
  "name": "device info, Heltec V3, firmware v1.19.0",
  "source": "hardware capture, <date>, Heltec V3 at companion-v1.19.0",
  "frame_hex": "0d 0e 32 08 40 e2 01 00 ..."
}
```

They live in `packages/meshcore_protocol/test/vectors/` and are read by a test
that asserts the parsers reproduce the fields we expect. A fixture is never
edited to make a test pass; if the firmware changes, the fixture and its source
note change together.

## Result

Until the checklist has been run on the two radios, ticket #8 stays open and the
"unverified" marks in `docs/protocol.md` stay where they are. The fake transport
keeps CI honest in the meantime; nothing is promoted from "unverified" to
"known" without a record here.
