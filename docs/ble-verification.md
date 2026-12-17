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

## Result — v1.0.0-rc.2, 15 Dec 2026

**Hardware:** Heltec V3 companion firmware `v1.19.0-a292187`, node **drifty**
(`a2700e82faa3`), BLE `MeshCore-drifty` / `44:1B:F6:FC:B8:21`, connected from a
OnePlus CPH2649 (Android 17) with the release APK. A second node is present as a
repeater contact; the two-radio companion-to-companion chat test is still
outstanding (#8).

**Passed on hardware**

| Flow | Observation |
| --- | --- |
| Fresh install / onboarding | Uninstalling and reinstalling opened `Connect radio`; scanning asked for nearby-devices permission, listed `MeshCore-drifty`, connected on tap and reached Chats. |
| Auto connect after launch | Force-stopping and relaunching reconnected without user action (`Radio connected`). |
| Link loss and backoff | A dropped session showed `No radio connected` with the queue notice and recovered within the 1–2 s backoff window. |
| Manual disconnect | `Disconnect` left the radio down for more than 32 s (no auto-reconnect); `Connect radio` → scan → tap reconnected. |
| Settings tabs | MeshCore opens by default, App is on the right, and the last tab survived a relaunch. |
| Connected card | `Connected to drifty` with `Heltec V3` and `v1.19.0-a292187` beneath it. |
| Radio settings validation | Frequency `1` was refused with `Not a valid value: 150.000 to 2500.000 MHz`; the radio stayed on `867.200 MHz`. |
| Statistics | Core battery `4192 mV`, uptime, noise floor `-87 dBm`, last RSSI `-56 dBm`, last SNR `13.00 dB`, packet counters populated. |
| Custom variables | Empty state shown because the radio reports none. |
| CLI console | `ver` returned `v1.19.0-a292187 (Build: 03-Dec-2026)`. |
| Sign data | `deadbeef` produced a signature dialog from the radio. |
| Channel send | Sending in `Public` added the bubble with day separator and time, no ticks, and the claimed-names banner. |
| Channel info | Slot 0, hash 11, key `8b3387e9c5cdea6ac9e5edbaa115cd72`, path hash mode 1 byte. |
| Participants | Empty state with the claimed-names note. |
| Flood scope / path hash dialogs | Opened with the documented choices; no changes were written. |
| Radio activity | Empty state until an asynchronous push arrives. |
| Channel transcript | CLI transcript for the repeater opens with `Log in` and `Log in to this node to send CLI commands.` |
| Advert path | The radio answered error 2 (no cached advert blob); the app showed the protocol error. |
| Direct failure path | A message to the offline contact `MC C` stayed `Not sent. Tap to retry.`; retrying failed again, as expected. |
| Notification deep link | `am start … --es threadKey channel:0` opened the Public thread from Chats. |
| Launcher icon | App info and launcher render the supplied mark with the `#D5F0F9` background. |

**Not proven on hardware**

- Two companion radios exchanging direct messages (ACK and `SEND_CONFIRMED`) and
  an inbound notification actually being posted/tapped. Requires a second
  chat-firmware radio; #8 stays open.
- Repeater login/CLI replies and status/binary/anonymous tools against a node
  whose admin password is known.
- Export/import private key, BLE PIN change, reboot and factory reset were not
  exercised to avoid changing the radio's secrets or state.

The checklist above remains the work plan for #8; the protocol layer keeps its
fake-transport coverage in CI in the meantime.

## Result — v1.1.0-rc.1, 15 Dec 2026

- The keepalive notification's text (read from `dumpsys notification
  --noredact`) is `Connected to drifty`, confirming the node name is used in
  the foreground-service notification.
- The Settings → MeshCore connected card was checked visually: the avatar and
  `Disconnect` sit on the card's vertical centre and the title stays on one
  line.
- Contacts → plus lists `Scan contact QR`, `Show my contact QR`, `Add by public
  key` and `Import advert packet`.
- `My QR` shows the generated QR, node name and full public key; the QR
  semantics label is `Contact QR code for drifty`.
- The `Scan` tab opens the camera preview under the instruction banner. The
  runtime camera permission was already granted and could not be revoked from
  `adb` (shell lacks `REVOKE_RUNTIME_PERMISSIONS`), so the denied/permanently
  denied UI was not exercised on device; it is covered by the page's explicit
  states and actions.
- **Not exercised on hardware:** decoding a physical QR held in front of the
  camera (no second display/device available in this pass). The decoder path is
  covered by automated tests that inject a valid contact QR, a channel QR and
  malformed values, and assert the resulting `CMD_ADD_UPDATE_CONTACT` frame or
  refusal. This remains worth a manual cross-device check.
- `mobile_scanner` and `qr_flutter` compile into the signed release APK; the
  camera preview itself works on the device.

## Result — v1.2.0, 15 Dec 2026

- The signed `meshbase-1.2.0-arm64-v8a.apk` installed over the running app on
  the CPH2649; `dumpsys package com.dw.meshbase` reported `versionName=1.2.0`
  and the connected card still showed `Connected to drifty` / `Heltec V3` /
  `v1.19.0-a292187`.
- Radio settings opened without the previous `expected AUTOADD_CONFIG` error
  snackbar. The optional reads populated from the radio: Auto-add config
  `mask 0, 0 hops`, allowed repeat frequencies
  `433.000 MHz, 869.495 MHz, 918.000 MHz`, tuning `rx 0, airtime 1000`.
  Default flood scope remained `—` because the radio reports none, not because
  a read failed.
- The repeater contact (`drifty's MC Repeater`) showed the new **Admin** section
  with only `Log in`: no `Log out`, `Request status`, `CLI transcript`, binary
  or anonymous row was present while logged out. `Request telemetry`, trace,
  path discovery, advert path, share and export stayed in Node tools.
- The login dialog showed `Log in`, the node name, the `Remember password`
  switch with its secure-storage note, and `Cancel` / `Save`.
- **Not exercised in this pass:** submitting the repeater password (login
  success, the remembered-password write/read and the post-login admin list),
  sending a contact card into a channel, and adding a received card. Those
  paths are covered by widget/unit tests; the password and the over-the-air
  message were not entered from the test shell.

## Result — two-radio pass, 16 Dec 2026

Two Heltec V3 companion radios on `v1.19.0-a292187` were connected at the same
time to separate phones: `goreth` to a CPH2649 (Android 17, app 1.3.1) and
`falroth` to a OnePlus 5 (Android 15, app 1.3.1).

**Observed on hardware**

- Both radios connected over BLE and showed their own node name in Settings.
- Sending a zero-hop advert from Radio settings on each radio refreshed the
  other radio's contact entry: `falroth` appeared on the CPH2649 and `goreth`
  appeared on the OnePlus 5, both with a fresh `Last heard` age. This proves
  the advert push plus `GET_CONTACT_BY_KEY` refresh path on two real radios.
- Receiving a channel message on the CPH2649 reproduced the crash twice
  (`10:28:44` and `10:33:12`), and on the OnePlus 5 at `10:28:04`; the
  CPH2649 crashed again at `11:11:33` on the public channel. The crash buffer
  shows `java.lang.StackOverflowError` from repeated
  `android.app.Notification.cloneInto` under
  `Notification$Builder.setPublicVersion`. The cause was one
  `Notification.Builder` reused to build both the public and private
  versions, making the public version point at itself. The source fix gives
  the public version its own builder; it is unit-tested in
  `android_native_test.dart` and needs the next APK to confirm on hardware.

**Still open for #8**

- Direct message A → B with `PACKET_ACK` / `SEND_CONFIRMED` observed on
  hardware after the notification crash fix.
- Confirming the notification posts and opens its thread from a real inbound
  message on the next build.
- Hardware checks for the other fixes in this pass: Bluetooth being switched
  on by the scan flow, the scan screen greying out while connected, a contact
  rename surviving the radio's `lastmod` refresh, and a newer advert updating
  the node name while the app-only local name stays unchanged.

## Pending hardware check — Signal Info (#119)

The Signal Info sheet is covered by widget/unit tests with a fake BLE RSSI
provider, a scripted transport and a fixed clock. It has **not** yet been
exercised on a physical radio in this slice. This slice adds no visible app
entry point on its own: ticket #121 owns mounting `SignalInfoAction` in the
main-tab toolbar (or a debug harness can mount the action directly). On a build
that mounts it:

- while connected, open the reusable Signal Info action and record the BLE
  RSSI in dBm, its captured-at time and the four bar/word scale;
- move away from the radio and tap Refresh: record whether the dBm and the
  qualitative bars change; no distance or link-quality claim should appear;
- compare the three LoRa RF rows with Settings → Statistics (same
  `CMD_GET_STATS` type 1 values) and the battery volts with the reported
  `batteryMv`; there must be no battery percentage;
- disconnect: the sheet must switch to the no-radio state, hide cached
  readings and disable Refresh;
- record the device/Android version and whether FlutterBluePlus `readRssi`
  succeeds through the existing Bluetooth connect grant without any new
  permission prompt. Rewrite this section as a dated hardware result when done.
