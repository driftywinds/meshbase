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

The controller listens from session creation and buffers pushes until the
handshake has installed the active radio. Once ready, `PUSH_CODE_MSG_WAITING` drains the queue. Overlapping requests share a drain
with one follow-up check. Returning to the foreground also checks for queued
messages in case a notification was missed. New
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
  `src/helpers/sensors/LPPDataHelpers.h`; type 240 polylines follow the variable length,
  signed deltas and factor table in the pinned CayenneLPP 1.6.1
  src/CayenneLPPPolyline.cpp. Arduino builds can omit the encoder.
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

## Received message metadata

The receive frames already expose every RF field the app persists; no guessing
or derived estimate is needed. The pinned firmware source is
`meshcore-dev/MeshCore` at `companion-v1.19.0`.

| Frame | Field | Wire layout and source | App handling |
| --- | --- | --- | --- |
| `PACKET_CONTACT_MSG_RECV_V3` (0x10) | SNR | byte 1, signed int8 ×4; two reserved bytes; `MyMesh.cpp:427-434` | `ContactMessage.snr` = byte / 4.0, dB; null for legacy 0x07 |
| `PACKET_CONTACT_MSG_RECV_V3` (0x10) | path length | byte 10; legacy 0x07 byte 7; `MyMesh.cpp:440` | `ContactMessage.pathLength` as received; 0xFF means direct on receive |
| `PACKET_CHANNEL_MSG_RECV_V3` (0x11) | SNR | byte 1, signed int8 ×4; two reserved bytes; `MyMesh.cpp:545-552` | `ChannelMessage.snr`; null for legacy 0x08 |
| `PACKET_CHANNEL_MSG_RECV_V3` (0x11) | path length | byte 5; legacy 0x08 byte 2; `MyMesh.cpp:559` | `ChannelMessage.pathLength` |
| `PACKET_CHANNEL_DATA_RECV` (0x1B) | SNR, path length | byte 1 signed int8 ×4; path length byte 5; `MyMesh.cpp:588-604` | `ChannelDataMessage.snr` and `.pathLength` |
| `PUSH_CODE_SEND_CONFIRMED` (0x82) | matched ACK and trip time | 9 bytes: code, ack u32 LE, trip-time u32 LE ms; `MyMesh.cpp:404-425` | `SendConfirmed.ack`, `.tripTimeMs`; only a direct send can match |

Path length on receive is an encoded byte, not a raw byte count: the low six
bits are the hop/hash count and the top two bits plus one are the hash size;
hash size 4 is reserved and the total may not exceed 64 bytes
(`src/Packet.cpp:13-17`, `src/MeshCore.h:22`). The host frame carries only this
metadata, never the path bytes. On receive 0xFF means the packet arrived via a
direct route; otherwise the packet was flooded and the byte is the encoded
`pkt->path_len` (`docs/companion_protocol.md`, "Path Length semantics differ
between send and receive"). The controller stores a valid non-0xFF encoded
byte and leaves null otherwise; the info card renders null as Not reported on
received messages and omits the received-only SNR and path rows for outbound
messages.

SNR is measured by this radio on the received frame only: V3 contact/channel
frames and channel-data frames carry it, legacy frames and sent messages do
not. The ACK trip time is measured by the radio from its own send timestamp
to the matched ACK (`trip_time = _ms->getMillis() - msg_sent`,
`MyMesh.cpp:415`) and is reported only in `SEND_CONFIRMED`. The package's
`messages_test.dart` and `responses_test.dart` cover these parser fields; the
app persists them through schema v8 (`docs/message-store.md`).

## LoRa nearby scan (control-data discovery)

The nearby scan is an on-demand, app-side session over the existing
`CMD_SEND_CONTROL_DATA` command. It is not Bluetooth scanning and needs no
location permission. The wire layouts below are from the pinned firmware and
the upstream payload document; the 12-second window is a Meshbase product
decision (issue #120), because the firmware has no completion push.

| Frame | Layout | Source |
| --- | --- | --- |
| DISCOVER_REQ payload | `0x80`, `type_filter`, `tag` u32 LE, `since` u32 LE | `docs/payloads.md` "DISCOVER_REQ (sub_type)"; `examples/simple_repeater/MyMesh.cpp:921-998`; `examples/simple_sensor/SensorMesh.cpp:808-840` |
| Command | `0x37` (`CMD_SEND_CONTROL_DATA`) + the payload above; first payload byte needs bit 7 (`0x80` has it) | `examples/companion_radio/MyMesh.cpp:55,2006-2013` |
| Control-data push | `0x8E`, `snr*4` i8, `rssi` i8, `path_len`, payload | `examples/companion_radio/MyMesh.cpp:797-817` |
| DISCOVER_RESP payload | `0x90 \| nodeType`, `remoteSnr*4` i8, `tag` u32 LE, pubkey 32 (or 8 prefix) | `docs/payloads.md` "DISCOVER_RESP (sub_type)"; `examples/simple_repeater/MyMesh.cpp:940-953` |
| Node types | chat 1, repeater 2, room 3, sensor 4; `type_filter` uses `1 << type` | `src/helpers/AdvertDataHelpers.h:7-11`; `examples/simple_repeater/MyMesh.cpp:941` |

- `buildDiscoveryRequest(tag: ..., typeFilter: 0x1C, since: 0)` builds the
  10-byte payload. `Commands.sendDiscoveryRequest` and
  `MeshcoreClient.sendDiscoveryRequest` wrap it. Bit 0 (`prefix_only`) is
  clear, so responders send the full 32-byte key; the parser still accepts the
  specified 8-byte prefix form and rejects every other length.
- `PUSH_CODE_CONTROL_DATA` is only raised for a direct zero-hop control packet
  whose first byte has bit 7 set (`src/Mesh.cpp:70-76`). Its header SNR/RSSI is
  what **this radio** heard from the responder; byte 1 of the reply payload is
  the **remote** SNR the responder reports for hearing the request (the split
  the official UI uses at `src/helpers/ui/companion-new/UITask.cpp:288-303`).
- Firmware **v1.19.0 / code 14** only implements the responder handler in the
  repeater and sensor examples (`simple_repeater/MyMesh.cpp:921-998`,
  `simple_sensor/SensorMesh.cpp:808-850`). The room-server example has no
  handler; the `0x1C` mask still asks for repeater, room and sensor bits as the
  ticket specifies. No firmware sends a completion push.
- Both command and push are marked **v8+** (`MyMesh.cpp:57,131`), and
  `DEVICE_INFO` reports the firmware code (`MyMesh.h:7`; `MyMesh.cpp:1048-1064`).
  `RadioController.canStartLoraScan` / `startLoraScan` gate on connected +
  `RadioDevice.supports(8)`, the existing capability convention.
- `LoraScanSession` (`lib/core/radio/lora_scan.dart`) owns the reactive state.
  One user start picks a random 32-bit tag, sends one request and opens a 12 s
  window; it never retries. Only a `DISCOVER_RESP` with that tag is accepted;
  the radio's own key (full or 8-byte prefix), malformed/other control payloads
  and duplicate 8-byte identities are dropped. Cancel keeps answers already
  received and ignores later tags; scan-again starts a fresh tag and clears the
  previous answers. Disconnect/link loss aborts an in-flight session. The
  controller consumes pushes in `_onPush` and exposes `loraScan`,
  `startLoraScan`, `cancelLoraScan` and `canStartLoraScan`.
- The screen (`openLoraScan` in `lib/features/scan/lora_scan_page.dart`) shows
  **Answered scan** only from the live tagged replies, and **Recently heard**
  only from saved contacts with a `lastAdvert`, excluding nodes that answered.
  A live unknown node has no name or position; it can be opened for
  add-contact when the full key arrived, and is never offered messaging or
  telemetry.

Golden vectors: `test/vectors/discovery_request.json` (command 0x37, payload
`80 1C <tag LE> 00000000`) and `test/vectors/discovery_reply.json` (0x8E push
with a repeater response), both consumed by `test/discovery_test.dart`.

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

The package currently has 118 Dart VM tests covering framing, every builder
and parser group, discovery control payloads, the session queue/timeout/
iterator lock, CayenneLPP scaling and the documented `#test` hashtag key.

## Open questions

Tracked as evidence gaps, not assumptions:

1. **Ordering and delivery of pushes** — the firmware can emit pushes from any
   callback and the ESP32 BLE queue can drop them; there is no ordering
   contract. (#8)
2. **Duplicate identity** — the app deduplicates repeated writes of a local
   ID. Each separately received frame survives, including same-second repeats.
   The wire has no ID to distinguish an actual replay from a repeat. (#8)
3. **Path-discovery application** — the firmware intercepts the response and
   does not update the contact; writing it back with `ADD_UPDATE_CONTACT` is the
   client convention. (#8)
4. **ACL bits above the lower two role bits** — meaning is not established.
5. **Large status/telemetry/binary frames** — frames above 176 bytes cannot be
   delivered over the BLE transport; the firmware does not fragment them.
6. **Active BLE PIN when the preference is 0** — the build/random pin is not
   host-readable; `DEVICE_INFO` reports the preference only.

### Channel datagrams

Both startup and live delivery retain the entire payload as hexadecimal text
with its data type. The chat bubble and Copy action use the full text. Older
truncated previews cannot be reconstructed from the local history.

## Experimental TCP / Wi-Fi

Connect radio → TCP / Wi-Fi accepts a host and port (default 5000, configurable
by TCP_PORT in companion-v1.19.0 examples/companion_radio/main.cpp). The radio
must run TCP companion firmware. Only use a trusted network. The host stream
has no transport encryption or peer authentication. No discovery scan runs.

FramedTransport follows src/helpers/wifi/SerialWifiInterface.cpp. One
RadioController owns the active link and runs the existing handshake. Like
BLE, connection resumes pending sends. Manual links use the foreground app,
replace the remembered BLE address and require explicit reconnection after
loss. The endpoint is never saved. Loopback and scripted tests cover framing,
drop handling and session integration. Physical Wi-Fi verification is pending.

## Experimental USB serial

Connect radio → USB serial lists Android USB devices only on request. Choose
one companion running USB serial firmware, using a USB host / OTG-capable
phone and data cable. Android requests device access through usb_serial.
The companion-v1.19.0 USB sketch in examples/companion_radio/main.cpp
uses Serial.begin(115200) with default 8N1. Framing follows
src/helpers/ArduinoSerialInterface.cpp. The connection uses the same
foreground-only manual lifecycle as TCP. On detach, select the device again.
Tests cover port setup, serial I/O, denial, refresh and unplug with fakes.
Real USB driver, phone and radio compatibility remains unverified.

## Sharing a tuning profile

Use Share next to Delete in Tuning profiles. Narrow windows place both
controls below the complete name and summary. Share sends the profile name
and the five tuning fields only. Links are plain data, so avoid sensitive names.

An Android link opens an editable preview. If the receiving app does not
make custom links tappable, copy the link and paste it into Import profile
link. The format is `meshbase://profile/v1/` plus canonical unpadded Base64URL
of UTF-8 JSON `[name, frequencyKhz, bandwidthHz, sf, cr, repeat]`. Invalid
links cannot be saved. Names must be unique for the radio. Import writes
only to the local profile library. Applying a profile is a separate action
with the existing hardware checks, repeat restrictions and confirmation.
