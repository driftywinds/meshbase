# The companion protocol layer

`packages/meshcore_protocol` owns the bytes between Meshbase and a companion
radio. It is pure Dart, imports no Flutter, and is exercised on the Dart VM by
golden-byte tests and a fake transport, so CI needs no radio and no emulator.

The pinned reference is `meshcore-dev/MeshCore` firmware **v1.19.0 / protocol
code 14**. Everything below is transcribed from that source unless marked
**unverified**.

## The transport seam

`MeshcoreTransport` (in `lib/src/transport.dart`) is the only thing the protocol
knows about the link:

```dart
abstract interface class MeshcoreTransport {
  Stream<Uint8List> get inbound;   // one host frame per event
  Future<void> send(Uint8List frame);
  Future<void> close();
  String get description;
}
```

Framing that belongs to the link is the transport's job, not the codec's:

| Link | Framing | Source |
| --- | --- | --- |
| BLE | one frame per write/notification, no length prefix; Nordic UART service `6E400001-B5A3-F393-E0A9-E50E24DCCA9E`, RX `…0002…`, TX `…0003…` | `docs/companion_protocol.md` |
| USB serial / TCP | `'<'` (0x3C) app→radio or `'>'` (0x3E) radio→app, then little-endian uint16 length, then the frame | `src/helpers/wifi/SerialWifiInterface.cpp` |

The BLE implementation is expected to request an MTU of 512 (the firmware build
caps its own frames at 176; the MTU request is a hint, not a contract). It lives
outside this package, in the app's `core/` layer, and will be the only code that
knows about `flutter_blue_plus`.

## Connecting — from the upstream protocol document

`docs/companion_protocol.md` ("BLE Connection") specifies the sequence, so the
connection code follows it rather than inventing one:

1. Scan for devices advertising the service UUID
   `6E400001-B5A3-F393-E0A9-E50E24DCCA9E`; optionally filter by a name
   containing "MeshCore".
2. Connect GATT and discover the RX characteristic
   `6E400002-B5A3-F393-E0A9-E50E24DCCA9E` (app writes) and TX
   `6E400003-B5A3-F393-E0A9-E50E24DCCA9E` (firmware writes, app listens).
3. Enable notifications on TX before sending anything.
4. Request MTU 512; write with response, not without.
5. Initial commands, in order: `CMD_APP_START`, `CMD_DEVICE_QUERY`,
   `CMD_SET_DEVICE_TIME`, `CMD_GET_CONTACTS`, `CMD_GET_CHANNEL` for each slot,
   then `CMD_SYNC_NEXT_MESSAGE` until `PACKET_NO_MORE_MSGS` (`0x0A`).
6. Listen for pushes, notably `PACKET_MESSAGES_WAITING` (`0x83`) and adverts.

The link may drop when idle: reconnect with exponential backoff
(`companion_protocol.md:84`). The default BLE pairing PIN is `123456`
(`docs/faq.md:688-689`), and the same PIN is reported in `PACKET_DEVICE_INFO`
bytes 4–7 as a 32-bit little-endian integer (`companion_protocol.md:703`).
Two hardware notes from `docs/faq.md`: a Heltec V3 has a small coil antenna
with a very short Bluetooth range (6.6), and a radio running repeater firmware
cannot be connected over Bluetooth at all — only BLE *companion* firmware can
(6.4) — so both test Heltecs must be flashed with companion firmware.

## Framing

A host frame is one type byte followed by a payload. Integers in payloads are
little-endian, strings UTF-8. The firmware's `#define MAX_FRAME_SIZE 176` is a
hard ceiling including the type byte, so `Frame` refuses anything larger at the
call site rather than on the air. Message text is capped separately at 160 bytes
(`MAX_TEXT_LEN`); chunking longer text into several frames is the app's job.

`FrameKind` splits the type space by firmware range: responses `0x00–0x1D`,
pushes `0x80–0x90`.

## Session

`MeshcoreSession` wraps a transport and separates the two kinds of traffic:

- `request(Frame)` resolves with the next **response** frame;
- `pushes` carries unsolicited frames — acknowledgements, inbound messages,
  adverts — so they are never mistaken for the answer to a command;
- `errors` reports malformed frames instead of dropping them.

**One command at a time — confirmed.** The protocol document's "Command-Response
Matching" section says to send one command, wait for the response before the
next, match it by response type, and allow a timeout of about five seconds
(`companion_protocol.md:110-139`). `MeshcoreSession` serialises callers;
per-command response-type matching lands with each command encoder.

## What is implemented

- **Packet codes and error codes** (`PacketCode`, `ErrorCode`), transcribed from
  the upstream "Packet Types" table.
- **Received-message parsers** for contact and channel messages, standard and
  V3 forms, including the 6-byte public-key prefix on contact messages, the
  optional 4-byte signature when text type is 2, and the V3 SNR byte (signed,
  divided by four). Covered by byte-level tests built from the documented
  layouts.
- **Device info parser** for the v3 layout — firmware version, contact cap
  (wire value × 2), channel slots, BLE PIN, build/model/version strings,
  client-repeat byte and path-hash mode. A short payload throws instead of
  guessing.
- **Battery and storage parser**.

## What the session will grow

Not implemented yet, listed so nothing is invented before it is needed:

- **Command encoders** for the operations the three tabs use — channels, direct
  messages, contacts, device info, radio parameters, CLI console. Each lands
  with its opcode cited to `MyMesh.cpp` and a golden vector.
- **Capability discovery** from `RESP_CODE_DEVICE_INFO` — firmware version,
  channel-slot count and contact cap are build-time firmware flags, never
  hardcoded.
- **Queue drain**: the radio holds 16 messages in RAM and hands them over one
  `SYNC_NEXT_MESSAGE` at a time; `PACKET_NO_MORE_MSGS` (`0x0A`) ends the loop
  (`companion_protocol.md:431`). `PACKET_MESSAGES_WAITING` (`0x83`) is the push
  that says something new arrived.
- **Chunking** of text over 160 bytes into sequenced frames.
- **Retry / acknowledgement** handling: the firmware suggests a timeout in the
  `SENT` response and reports confirmation as a push; the app must not invent
  its own timeouts.

## Golden vectors

`test/vectors/*.json` are the contract with the firmware. Each file is:

```json
{
  "name": "device query with target protocol version 3",
  "source": "meshcore-dev/MeshCore v1.19.0, examples/companion_radio/MyMesh.cpp …",
  "frame_hex": "16 03"
}
```

A vector is never edited to make a test pass. If firmware moves, the vector and
its `source` move together in the same commit, and the pin in `AGENTS.md` moves
with them.

## Open questions

Tracked as evidence gaps, not assumptions:

1. Whether the firmware allows the MTU to stay below 176 on some radios. (#8)
2. Whether group-message sends need the same acknowledgement path as direct
   messages. (#8)

Resolved from the upstream document (no hardware needed): command ordering
(one at a time), the queue-drain termination code (`0x0A`), and inbound sender
identity — contact messages carry the sender's 6-byte public-key prefix; channel
messages carry a channel index and **no sender identity**. That last one is why
the UI must never present a channel sender as verified.
