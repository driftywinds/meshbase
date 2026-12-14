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

**Provisional — resolved by ticket #8.** Firmware source names the response and
push ranges, but whether more than one command may be outstanding at a time has
not been confirmed against hardware. The session assumes one at a time and
serialises callers; if hardware disproves that, `MeshcoreSession` changes and
callers do not.

## What the session will grow

Not implemented yet, listed so nothing is invented before it is needed:

- **Command encoders** for the operations the three tabs use — channels, direct
  messages, contacts, device info, radio parameters, CLI console. Each lands
  with its opcode cited to `MyMesh.cpp` and a golden vector.
- **Capability discovery** from `RESP_CODE_DEVICE_INFO` — firmware version,
  channel-slot count and contact cap are build-time firmware flags, never
  hardcoded.
- **Queue drain**: the radio holds 16 messages in RAM and hands them over one
  `SYNC_NEXT_MESSAGE` at a time; the loop terminates on the firmware's
  "no more messages" response (**unverified**: exact code from source).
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

1. Response ordering — can two commands be outstanding at once? (ticket #8)
2. The exact "no more messages" response code that ends a queue drain. (#8)
3. Whether the firmware allows the MTU to stay below 176 on some radios. (#8)
4. Whether group-message sends need the same acknowledgement path as direct
   messages. (#8)
