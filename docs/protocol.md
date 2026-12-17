# The companion protocol layer

`packages/meshcore_protocol` owns the bytes between Meshbase and a companion
radio. It is pure Dart, imports no Flutter, and is exercised on the Dart VM by
golden-byte tests and a fake transport, so CI needs no radio and no emulator.

The pinned reference is `meshcore-dev/MeshCore` firmware **v1.19.0 / protocol
code 14**. Everything below is transcribed from that source unless marked
**unverified**. Where the firmware and `docs/companion_protocol.md` disagree,
the firmware wins; the known divergences are listed at the end.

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

The app's BLE transport requests MTU 512 (the firmware caps its own frames at
176; the MTU request is a hint), writes with response and enables TX
notifications before the first command. It lives in `lib/core/radio/`, outside
this package.

## Connecting

`docs/companion_protocol.md` ("BLE Connection") specifies the sequence, and
`MeshcoreClient.handshake()` follows it:

1. `CMD_APP_START` — own identity, radio parameters, node name.
2. `CMD_DEVICE_QUERY` (protocol version 3) — firmware limits, BLE PIN
   preference, path hash mode. The version byte opts into V3 message frames.
3. `CMD_SET_DEVICE_TIME` — set only forward; the radio never moves backwards.
4. `CMD_GET_CONTACTS` — the whole iterator.
5. `CMD_GET_CHANNEL` for every slot reported by `DEVICE_INFO`.
6. `CMD_SYNC_NEXT_MESSAGE` until `RESP_CODE_NO_MORE_MESSAGES` (`0x0A`).

Pushes start after the handshake: `PUSH_CODE_MSG_WAITING` drains the queue,
adverts refresh contacts, and the request replies (telemetry, trace, status,
binary, path discovery, login) reach the UI through a typed event stream.

The link can drop when idle. The app reconnects to the remembered radio with
backoff (1, 2, 4, 8, 16 then 30 seconds) and stops when the user disconnects.
That behaviour and the offline queue live in `lib/core/radio/radio_controller.dart`,
not in this package (ADR-0006).

## Framing and limits

A host frame is one type byte followed by a payload. Integers are little-endian
except CayenneLPP, whose values are big-endian. Strings are UTF-8 and are not
guaranteed to be NUL-terminated on the wire.

| Limit | Value | Source |
| --- | --- | --- |
| Host frame including type byte | 176 bytes | `src/helpers/BaseSerialInterface.h:5` |
| Direct text air limit | 160 bytes; 158 when the attempt byte is > 3 | `src/helpers/BaseChatMesh.h:8`, `src/helpers/BaseChatMesh.cpp:463-482` |
| Plain direct text deliverable over companion BLE | 157 bytes (176 frame − 3 ATT header − 16 V3 contact header) | `MyMesh.cpp:427-454`, `SerialBLEInterface.cpp:29` |
| Channel text | 160 bytes including the firmware's `"<name>: "` prefix | `src/helpers/BaseChatMesh.cpp:530-548` |
| Channel-data payload | 165 bytes on air | `MyMesh.cpp:1219-1227` |
| Signing buffer | 8192 bytes | `MyMesh.cpp:142` |
| Offline queue | 16 frames, RAM only | `MyMesh.h:61-63` |

`Frame` refuses anything above the host-frame limit at construction, not on the
air. `FrameKind` splits the type space: responses `0x00–0x1D`, pushes
`0x80–0x90`.

## Session

`MeshcoreSession` separates responses from pushes:

- `request(Frame)` resolves with the next **response** frame;
- `pushes` carries unsolicited frames — acknowledgements, inbound messages,
  adverts — so they are never mistaken for the answer to a command;
- `errors` reports malformed frames instead of dropping them;
- `done` completes when the transport closes or the session is closed.

Commands are queued and sent **one at a time**, as the protocol document's
"Command Queue Management" requires. Each response waits at most five seconds
(`responseTimeout`); a timeout throws `MeshcoreTimeoutException` and the queue
moves on. There are no request ids, so a late response cannot be told apart from
the next command's reply when the two have the same type. The session does
what the frame layout allows: `response_match.dart` lists the acceptable
response types for each command, a mismatched response is reported on `errors`
as `MeshcoreUnexpectedResponse` and discarded while the waiter keeps waiting,
and responses buffered between commands are dropped before the next command is
sent. `sendOnly` commands (reboot, factory reset, self telemetry) also go
through the queue so they cannot interleave with a request. The link owner still
treats a timeout as an unhealthy link and does not silently retry the same
command.

The contact iterator holds the link exclusively from `CONTACTS_START` to
`END_OF_CONTACTS`, so no other command can interleave with its frames
(`MyMesh.cpp:1229-1249,2567-2592`).

## What is implemented

**Frames and parsers**

- All 59 `CMD_*` opcodes have a builder in `lib/src/commands.dart`, including
  the `sendOnly` commands (reboot, factory reset, self telemetry).
- Every `RESP_CODE_*` and `PUSH_CODE_*` has a parser in
  `lib/src/responses.dart`, `lib/src/messages.dart` or `lib/src/packets.dart`.
- Device info, self info, battery/storage, contacts, channel info, stats
  (core/radio/packets), tuning, auto-add, allowed repeat frequencies, flood
  scopes, custom vars, advert path, export contact, private key, CLI reply,
  signing, and all request/response pushes.
- Contact and channel messages in both the legacy and V3 layouts, including
  the V3 SNR byte and the signed-type 4-byte sender prefix.
- CayenneLPP telemetry decoding (`lib/src/cayenne_lpp.dart`) with the scaling in
  `src/helpers/sensors/LPPDataHelpers.h`; variable-length polyline entries are
  refused rather than guessed.
- `hashtagChannelKey()`, the documented client convention first 16 bytes of
  `SHA256("#name")` (`docs/companion_protocol.md` "Channel Types").

**Behaviour**

- `sendText` passes the attempt byte; the app increments it on retry and
  enforces 158 bytes above attempt 3.
- `getContacts` runs the full iterator under the link lock.
- `drainMessages` loops until `NO_MORE_MESSAGES`; the radio has already removed
  each frame, so the caller persists it.
- `exportPrivateKey` returns null on `RESP_CODE_DISABLED`;
  `importPrivateKey` returns false.
- `hasConnection` maps `OK`/`NOT_FOUND` to true/false.
- `sendRawData`, `sendRawPacket`, `sendControlData`, `sendChannelData`, `sign*`
  validate their inputs against the firmware limits before sending.

## Evidence and divergences

Firmware source beats the protocol document. Recorded divergences:

| Document says | Firmware does | Handled by |
| --- | --- | --- |
| Channel send answers `PACKET_MSG_SENT` | `RESP_CODE_OK` (`MyMesh.cpp:1183-1187`) | `sendChannelText` expects OK |
| `SEND_CONFIRMED` ACK is 6 bytes | 9 bytes: code, ack u32, trip-time u32 (`MyMesh.cpp:404-425`) | `parseSendConfirmed` needs 9 |
| `RESP_CODE_ERR` error byte is optional | always two bytes (`MyMesh.cpp:158-163`) | `parseErrorCode` accepts both but writers send two |
| Text limit is 133 characters | 160 bytes (`BaseChatMesh.h:8`) | builders use bytes |
| Channel data up to 167 bytes | 165 rejected above (`MyMesh.cpp:1219-1227`) | builder caps at 165 |

## Golden vectors and tests

`test/vectors/*.json` are the contract with the firmware. Each file carries a
`name`, the upstream `source` and the `frame_hex`. A vector is never edited to
make a test pass: if the firmware pin moves, the vector and its `source` move in
the same commit, and `AGENTS.md` moves with them.

The package currently has 96 Dart VM tests covering framing, every builder and
parser group, the session queue/timeout/iterator lock, CayenneLPP scaling and
the documented `#test` hashtag key.

## Open questions

Tracked as evidence gaps, not assumptions:

1. **Ordering and delivery of pushes** — the firmware can emit pushes from any
   callback and the ESP32 BLE queue can drop them; there is no ordering
   contract. (#8)
2. **Duplicate identity** — frames carry no message id; the app dedupes on
   thread + receive time + claimed sender + text, which cannot distinguish two
   genuinely identical messages in the same second. (#8)
3. **Path-discovery application** — the firmware intercepts the response and
   does not update the contact; writing it back with `ADD_UPDATE_CONTACT` is the
   client convention. (#8)
4. **ACL bits above the lower two role bits** — meaning is not established.
5. **Large status/telemetry/binary frames** — frames above 176 bytes cannot be
   delivered over the BLE transport; the firmware does not fragment them.
6. **Active BLE PIN when the preference is 0** — the build/random pin is not
   host-readable; `DEVICE_INFO` reports the preference only.
