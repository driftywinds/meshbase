# Signal info

Signal info is a reusable, read-only diagnostic bottom sheet. It reports three
separate measurements and never combines them into one “signal” verdict:

| Section | Measurement | Scope |
| --- | --- | --- |
| Phone-to-radio connection | exact dBm plus four qualitative bars | this phone's Bluetooth connection to the companion radio |
| Radio latest LoRa RF stats | last RSSI, last SNR and noise floor | the radio's latest LoRa packet, radio-wide |
| Radio battery | volts from the last device-info reading | the companion radio; never a percentage |

It is deliberately **not** in a main-tab app bar yet. The reusable action lives
in `lib/features/tools/signal_info.dart`; the universal toolbar ticket (#121)
owns where the optional Signal icon appears and how it is configured. No
settings, routes or existing toolbar were changed for this surface.

## Entry points

- `SignalInfoAction(model:, controller:, clock:, icon:)` is an `IconButton`
  with the `Signal info` tooltip. A toolbar can put it in its actions list;
  tapping it opens the sheet. It is also enabled with no controller so the
  honest no-radio state is reachable.
- `showSignalInfo(context, model:, controller:, clock:)` opens the modal bottom
  sheet directly.
- `SignalInfoSheet(model:, controller:, clock:)` is the widget the sheet and
  widget tests mount.
- `clock` is an optional test seam; production uses `DateTime.now`.

The sheet follows the active light/dark palette and uses theme tokens
(`context.palette`, spacing and radius tokens, `SectionHeader`, `MeshCard`,
`ValueRow`, `EmptyState`). Its
content scrolls inside a height-capped safe area so the three groups fit phone
widths.

## Phone-to-radio connection

`BleMeshcoreTransport` implements the app-level `LinkRssiSource` capability in
`lib/core/radio/link_rssi.dart`. It reads the connected peripheral through
FlutterBluePlus `BluetoothDevice.readRssi(timeout: 5)` (dependency 2.3.17).
That is an Android Bluetooth stack link measurement, not a MeshCore or LoRa RF
measurement. It needs no new Android permission: the existing Bluetooth
connect grant covers it, and this change adds no manifest or dependency entry.

`RadioController.readLinkRssi()` exposes the read to the UI. Its result is a
`LinkRssiReading` with an explicit status:

| Status | Meaning | `dbm` |
| --- | --- | --- |
| `available` | the transport returned a measurement | measured integer |
| `disconnected` | no session; no connected transport; the stack reported `deviceIsDisconnected`; or the session/transport changed while a read was in flight | `null` |
| `unsupported` | the attached transport does not implement `LinkRssiSource`; missing plugin; `UnimplementedError`; `UnsupportedError` | `null` |
| `error` | timeout, adapter off, other Bluetooth stack error, or the provider threw | `null` |

The controller never substitutes a value and never uses a previous reading for
a disconnected link. Tests use `FakeRssiTransport` in
`test/fake_rssi_transport.dart`, which wraps the protocol `FakeTransport` and
counts reads.

The qualitative bars are a presentation scale beside the exact dBm, not a
calibrated link-quality score, range or reliability guarantee:

| Measured RSSI | Bars | Word |
| --- | --- | --- |
| ≥ −60 dBm | 4 | Strong |
| −61 to −70 dBm | 3 | Good |
| −71 to −80 dBm | 2 | Fair |
| below −80 dBm | 1 | Weak |

`bleRssiBars` in `lib/features/tools/signal_info.dart` holds the thresholds.
The group also says this is the Bluetooth link, not the radio's LoRa signal,
and that bars are a UI scale.

## Radio latest LoRa RF stats

Tapping Refresh, or first opening the sheet, sends `CMD_GET_STATS` type 1
through `RadioController.getStats(1)`. The existing protocol parser returns a
`LinkStats` from `RESP_CODE_STATS`
(`packages/meshcore_protocol/lib/src/responses.dart`, cited there to
`MyMesh.cpp:1905-1955`):

- `lastRssi` — last packet RSSI, dBm;
- `lastSnr` — last packet SNR, dB (`i8 / 4`, shown to two decimals);
- `noiseFloor` — noise floor, dBm.

These are the radio's latest packet figures, radio-wide. The sheet explicitly
says they are not per contact or per hop. It does not derive them from the BLE
RSSI, carry them to a contact, or claim a hop/contact SNR. It sends a fresh
type-1 request on open and every Refresh; it does not poll, persist history or
invent a timestamp from the radio (no radio clock is involved).

## Radio battery

The battery row is `RadioDevice.batteryMv` from the last device-info read,
rendered as volts (`mV / 1000`, two decimals through
`RadioDevice.batteryLabel`; 4150 mV → `4.15 V`). That value is filled from
`CMD_GET_BATTERY` at the handshake and refreshed by `RadioController.refreshSelf`
after radio settings writes. It is not refetched by opening Signal Info, so it
can be older than the RSSI/stats capture time. Statistics requests a fresh
battery value through `CMD_GET_STATS` type 0 instead. The Signal Info card says
the battery comes from the last device-info read and is not live. No percentage
is computed or displayed.

If the radio is connected but has no device/battery value, the battery group
shows an unavailable notice and the other groups remain. If no radio is
connected, the whole sheet shows the no-radio empty state and hides cached
battery and stats data instead of presenting stored values as current.

## Freshness and failures

- Opening and Refresh start both reads. The sheet shows `Reading BLE link and
  radio stats…` until both settle, then stamps the capture with the local clock.
  Each fresh group says it was captured at that time, is not continuous, and
  can be read again with Refresh.
- RSSI and RF stats fail independently. An unsupported/erroring RSSI leaves RF
  stats and battery visible; a stats firmware error or malformed reply leaves
  BLE RSSI and battery visible. A failed group shows a notice, not a dBm row or
  bars. RF stats use `describeError` for its detail (including the firmware
  unsupported-command message).
- The sheet listens to the model while open. Losing the link replaces all
  readings with the no-radio empty state and disables Refresh; a battery value
  updated in the model appears as `batteryMv` changes.
- A pending read that outlives its session is discarded by the controller; a
  stale `available` value never replaces the disconnected state.

## Tests

- `test/link_rssi_test.dart` covers the FlutterBluePlus adapter outcome mapping
  (measured dBm, disconnected, timeout/adapter/stack errors, missing API), the
  controller capability seam, stale in-flight reads after disconnect, and the
  four-bar thresholds/words. `FakeRssiTransport` is the injected provider.
- `test/signal_info_test.dart` is the phone-width (360×720 and 320×568) widget
  suite: the reusable action opens a `BottomSheet`; all three labelled groups
  and values appear; bars, scope and freshness captions are present; loading
  settles; Refresh re-reads both sources and changes values and timestamps;
  unsupported/error BLE RSSI, firmware-unsupported/malformed stats, no
  controller, disconnected remembered radio, link loss while open, missing
  battery and narrow layout are handled. Clocks are fixed test values and the
  protocol/radio clock is never faked as a measurement.

The pure protocol package is unchanged: `LinkStats` parsing was already tested
by its golden-vector suite. No new hardware permission is added.

## Not included / hardware status

Out of scope for this slice: placing the action in the main-tab toolbar or
persisting toolbar choices (#121), periodic background polling, signal history,
per-contact/per-hop SNR, a battery percentage, extra permissions, Wi-Fi/LoRa
ranges or positioning claims.

The BLE reader follows the FlutterBluePlus 2.3.17 API and its mapping is
unit-tested through the callback seam. No physical radio was available in this
slice to capture `readRssi` output again; the pending physical check is listed
in [ble-verification.md](ble-verification.md).
