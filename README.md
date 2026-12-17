# Meshbase

**A modern Material 3 Android client for [MeshCore](https://github.com/meshcore-dev/meshcore) mesh radios.**

Meshbase talks to a MeshCore companion radio over Bluetooth and turns it into
chats, contacts and full device configuration. The radio is a link and a control
surface; it keeps almost no history, so the app is the system of record for
messages, threads and the read position it can prove.

Dark only, Material 3, one hand-tuned design language (ADR-0002,
[design system](docs/design-system.md)).

## What it does

- **Chats** — direct conversations with delivery states (queued, sent,
  acknowledged, failed) and tap-to-retry with the firmware attempt byte; channel
  threads with claimed-sender avatars, day separators, grouping, copy and
  jump-to-latest. A message composed offline is queued and sent after the next
  connect.
- **Contacts** — add by public key, import an advert packet, scan a MeshCore
  contact QR or show this node's own QR (`meshcore://contact/add…`); edit the
  full contact frame (name, type, flags, path bytes and hash size), refresh one
  contact from the radio, request telemetry, trace a known path with hop SNRs,
  apply a discovered path, view an advert path, share/export, binary and
  anonymous requests, and log in to repeaters, sensors and room servers. Share
  a contact link in a channel as a contact card; incoming cards can be added
  after confirmation. Admin tools stay hidden until the radio reports a
  successful login, and a remembered password is kept in Android Keystore
  storage.
- **Remote CLI** — a per-node transcript for repeaters, sensors and room
  servers: commands go out as `TXT_TYPE_CLI_COMMAND`, replies are kept apart
  from plain chat, and the console is gated on the link and on login.
- **Channels** — list/add/edit/remove slots, generate a random or hashtag PSK,
  send channel-data datagrams, and inspect slot/hash/key/path-hash mode.
- **Settings** — radio parameters with firmware validation, TX power, advert
  name/location, path hash mode, default and session flood scopes, auto-add
  config, allowed repeat frequencies, tuning, custom variables, BLE PIN,
  private-key export/import, reboot, factory reset, statistics, device clock and
  the radio activity log.
- **Signal info** — a reusable action opens a diagnostic sheet separating
  phone↔radio BLE link RSSI (exact dBm plus qualitative bars), the radio's
  latest radio-wide LoRa RF stats (`CMD_GET_STATS` type 1), and battery volts
  from the latest `batteryMv`, with honest loading, fresh-capture, error,
  unsupported and disconnected states. It is not placed in a main-tab toolbar
  yet; the universal toolbar owns that action slot.
- **Advanced tools** — signing, raw data, raw packet injection, control data and
  self telemetry, every input validated before a frame is built.
- **Lifecycle** — first-run onboarding, remembered radio, foreground keepalive
  service, reconnect with exponential backoff, queued-send resume, and one local
  notification per conversation with a deep link back to the thread.
- **Map** — an OpenStreetMap base map in Meshbase's dark theme with visible
  attribution; marker, filter and card slices are tracked on the
  [Maps map](https://github.com/driftywinds/meshbase/issues/93).

## Architecture

| Path | What lives there |
| --- | --- |
| `lib/` | Flutter application: shell, features, theme and shared widgets |
| `lib/core/` | app model and store, radio controller, BLE transport, notifications |
| `packages/meshcore_protocol/` | pure-Dart companion protocol: frames, builders, parsers, session |
| `test/` | unit, widget and protocol-integration tests |
| `docs/` | protocol, store, chat/contact/design notes, ADRs, agent docs |
| `.github/workflows/` | pull-request gate and tag-driven Android release |

The protocol package owns every byte and imports no Flutter, so its golden-byte
and fake-transport tests run on the Dart VM in CI with no radio or emulator.

## Development

Flutter 3.50.3 / Dart 3.14.3. There is deliberately **no Android SDK on the
development machine**: `flutter build apk` is expected to fail there. The local
gate is:

```powershell
dart format --set-exit-if-changed lib test packages/meshcore_protocol/lib packages/meshcore_protocol/test
flutter analyze
flutter test
cd packages/meshcore_protocol; dart test
```

On this Windows box, source `tool/dev-env.ps1` first: it redirects Flutter's
writable directories onto `W:` (see `AGENTS.md`, "Environment"). APKs are built
by the release workflow, never locally.

## Releases

Pushing a `vX.Y.Z` tag (or dispatching `release.yml`) builds a signed
arm64-v8a APK and publishes it as a prerelease with `SHA256SUMS`. The version is
compiled into the app. Signing material only exists in GitHub Actions secrets.

## Documentation

- [Protocol layer](docs/protocol.md) and the firmware capability catalogue
  (`_research/meshcore-capabilities.md`, local clone pin)
- [Message store](docs/message-store.md)
- [Chat thread](docs/chat-thread.md)
- [Contact types and tools](docs/contact-types.md)
- [Design system](docs/design-system.md)
- ADRs: [own the protocol](docs/adr/0001-own-the-companion-protocol.md),
  [dark only](docs/adr/0002-dark-only-interface.md),
  [SQLite](docs/adr/0003-sqlite-sqflite-fts5.md),
  [search without FTS5](docs/adr/0004-search-without-fts5.md),
  [notifications](docs/adr/0005-native-notifications.md),
  [link ownership](docs/adr/0006-link-ownership-and-reconnect.md)
- [BLE verification playbook](docs/ble-verification.md)
- [Signal info](docs/signal-info.md)

## Out of scope

- **Cloud accounts and internet bridging** (internet messaging, global channel,
  spam blocking, wardriving, observers, a community map): they need a vendor
  backend that this app deliberately does not use.
- **Phone GPS and keyed map tile providers**: the map uses radio/advert
  coordinates and OpenStreetMap tiles only (ADR-0002 dark theme applies).
- **Server-side history**: the radio keeps none; Meshbase does not invent one.
- **Sender verification for group messages**: the host protocol carries no
  signature for them, so names stay labelled as claimed.
