<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/meshbase-logo-light.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/meshbase-logo.svg">
    <img src="assets/meshbase-logo.svg" width="132" height="132" alt="Meshbase logo">
  </picture>
</p>

<h1 align="center">Meshbase</h1>

<p align="center">A modern Android client for MeshCore mesh radios — chat, configure and tinker.</p>

<p align="center">
  <a href="https://github.com/driftywinds/meshbase/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/driftywinds/meshbase?include_prereleases&amp;label=release"></a>
  <a href="pubspec.yaml"><img alt="Flutter 3.50.3" src="https://img.shields.io/badge/Flutter-3.50.3-02569B?logo=flutter&amp;logoColor=white"></a>
</p>

## What is Meshbase

Meshbase is a Material 3 Android app for talking with people, managing nodes and
configuring **MeshCore** companion radios. It works with one radio at a time
without an account or a vendor service. Bluetooth Low Energy is the default.
[Experimental manual connections](docs/adr/0006-link-ownership-and-reconnect.md#experimental-manual-links)
support USB serial and TCP over Wi-Fi. Use TCP only on trusted networks
because the connection is unencrypted.

The radio is the link and control surface; its message queue is volatile and
almost none of your history survives there. Meshbase stores chat history, unread
positions, drafts and preferences on the phone, so it is the system of record.
It ships Dark (default), Light and System themes with six curated accents
(green, blue, teal, amber, rose and violet). Screens follow the
[design system](docs/design-system.md).

## Features

- **Chats** — Direct messages, public/private channels and separate CLI
  transcripts. Search locally without a radio; mute a conversation; clear one
  thread or all history. Delivery marks distinguish **Queued** (waiting for
  the radio), **Sent** (accepted by the radio), **Acknowledged** (a matched
  direct-message ACK, not a read receipt) and **Not sent**. Tap a failed message
  to retry; an offline direct message waits and is sent after connecting.
  Compact and Descriptive display modes explain those states.
  Rapid sends queue in order. Long direct and channel texts split into
  numbered parts with a notice and individual delivery states. Tap **Read
  together** on the final part of a complete incoming sequence to copy or
  read it as one message.
- **Reading and composing** — Persistent per-thread drafts (CLI drafts stay in memory), a live UTF-8 byte-budget counter,
  four chat text-size presets, retained scrollback with older-message paging,
  unread counts and a jump-to-unread divider. Channel bubbles label sender names
  as claimed and offer `@[Name]` autocomplete; a channel can notify for mentions
  only using a local text match.
- **Telemetry history** — Compare numeric readings for two nodes on a shared
  timeline, adjust retention, export CSV and clear history. Samples can include reported locations.
- **Contacts** — Scan a contact QR or show your own, add a contact by public key,
  or import an advert. Edit the full contact frame, keep a private local display
  name, refresh one contact, request telemetry, trace a known path with hop SNRs,
  and discover or reset a route. Repeater, sensor and room-server tools include
  binary and anonymous requests; room servers can receive messages and repeaters,
  sensors and room servers can run an admin CLI after login. Share a contact as
  a QR or a chat card, and post adverts zero-hop or flood-routed. Sort and filter
  favourites; swipe for **Message** or **Favourite** without dismissing a row.
  **Heard devices** keeps per-radio advert snapshots, including unsaved nodes,
  with the evidence for each age and no invented SNR.
- **Map** — An interactive OpenStreetMap base map with attribution, radio and
  advertised contact markers, and clustering with an overlap chooser so stacked
  nodes remain selectable. Search by name or key prefix; filter by type, last
  heard and key prefix; fit markers and open a node's card, chat or details.
  Camera and filters persist across launches. Radio settings has a map location
  picker with a crosshair, optional phone fix or manual coordinates. **Go to my
  location** draws a separate phone dot; it is never a node position. Node
  positions come from radio or advert reports. **Offline maps** lets you save
  a simplified OpenFreeMap vector extract around the map center or import
  GeoJSON. Downloading shares nearby tile coordinates with OpenFreeMap.
  Switch between Live and Downloaded in the [map library](docs/maps.md#offline-vector-regions).
- **Radio settings and channels** — Tune frequency, bandwidth, spreading factor,
  coding rate and TX power; with the corresponding firmware support, toggle
  repeat, edit the advertised name and location, send adverts, choose path hash
  size, default/session flood scopes and auto-add. Inspect allowed repeat
  frequencies, radio time, manual-add/telemetry/advert/multi-ACK parameters and
  tuning. Radio parameter changes are confirmed before the write. Manage
  channel slots with a random name hash or hashtag key. Scan a MeshCore
  channel QR from Channels or open a saved channel to show its code after
  screen-lock verification. An optional region scope is shown for review
  and does not change radio-wide settings. Send channel-data
  datagrams. Maintenance covers the BLE PIN, private-key export/import with
  screen-lock protection on export, reboot and factory reset.
- **Tools** — **Signal info** separates phone↔radio BLE RSSI, the radio's latest
  radio-wide LoRa RF stats and battery voltage, on demand. **Statistics** reads
  core, radio and packet counters; **Custom variables** reads and edits values
  the firmware exposes; **Radio activity** shows a live, capped, in-memory list
  of asynchronous pushes. A **CLI console** sends commands to the radio itself
  (firmware code 14+). **Advanced tools** validates inputs for signing, raw
  data, packet injection, control data and self telemetry. **LoRa nearby scan**
  asks capable repeaters and sensors for a tagged reply and distinguishes live
  answers from contacts recently heard.
- **Connect, onboarding and lifecycle** — Scan and pair over BLE; the app
  restores preferences and local history before Bluetooth is ready. A guided
  first-run flow takes you through connecting, choosing an offline starter
  preset (or keeping/customising settings), naming the node, and optionally
  joining Public in an empty slot or adding a contact. Explicit steps report
  read-back outcomes; **Skip setup** writes nothing to the radio. A remembered
  radio reconnects with backoff, a foreground service keeps the link alive, and
  queued direct sends resume on connect. Local notifications are grouped per
  conversation, with a deep link into the thread and optional hidden previews.
- **Appearance and toolbar** — Settings → App offers theme mode, accent, chat
  bubble text size, delivery status display and **Main tab toolbar**. Choose
  and reorder the Bluetooth, Signal info and LoRa scan icons shared by the
  four main tabs; the advert menu always stays. Bluetooth and Signal info are
  enabled by default; LoRa scan is optional. Settings → App also has message-
  preview hiding, history clearing and software licences.
- **Security and privacy** — History, contacts and preferences stay on the
  device; Android backup and device-to-device transfer are disabled. Private
  keys, channel PSKs and the radio PIN are not stored in the app's message
  store and kept out of logs and repository files. Private-key export asks for
  the phone's screen lock and blocks screenshots while the key is shown.
  Remembered admin passwords use Android Keystore-backed secure storage only
  after a successful login. The release signing key exists only in GitHub
  Actions secrets. Channel names are unverified claims. Direct messages have no
  verified-sender badge either: the host protocol exposes no signature to prove
  identity. The companion protocol is implemented clean-room from firmware and
  protocol sources.

### Emoji

Meshbase bundles JoyPixels 11.0 © 2026 JoyPixels Inc. with permission for chat reaction icons only.
The font is excluded from the source license. Check [JoyPixels licensing](https://joypixels.com/license)
before redistributing it. Android controls the keyboard and system notifications.
Messages use ordinary Unicode on the radio.

## Screenshots

Screenshots of the app are coming soon.

<!-- Intended shots: chat thread; chats list; contacts; map; radio settings.
     add docs/screenshots/*.png here -->

## Install

Download an APK from the [Releases page](https://github.com/driftywinds/meshbase/releases).
Releases marked **stable** are the latest promoted build; a suffix such as
`-dev.N` marks a prerelease. There is no Play Store listing.

Use a **MeshCore companion-firmware** radio, not a standalone repeater, sensor
or room-server build. Meshbase's pinned reference is companion firmware
**v1.19.0 / code 14**; some controls are gated by the firmware version your radio
reports.

| Release asset | Target |
| --- | --- |
| `meshbase-VERSION-arm64-v8a.apk` | arm64 Android phones; the tag-push and default dispatch build |
| `meshbase-VERSION-armeabi-v7a.apk` | 32-bit ARM Android devices; manual dispatch only |
| `meshbase-VERSION-x86_64.apk` | x86_64 Android devices; manual dispatch only |
| `meshbase-VERSION-universal.apk` | One APK for multiple ABIs; manual dispatch only |
| `meshbase-VERSION.aab` | Android App Bundle; manual dispatch with the AAB option enabled |

Each release also publishes `SHA256SUMS` for its artifacts.

## Development

The project targets **Flutter 3.50.3 / Dart 3.14.3**. The Flutter app entry
point is `lib/main.dart`, the Android application ID is `com.dw.meshbase`, and
the minimum Android version follows Flutter's `minSdkVersion`.

There is deliberately **no Android SDK on the development machine**: APKs are
built in GitHub Actions. The local gate is:

```powershell
flutter pub get
dart pub get -C packages/meshcore_protocol
dart format --output=none --set-exit-if-changed lib test packages/meshcore_protocol/lib packages/meshcore_protocol/test
flutter analyze
dart analyze packages/meshcore_protocol
flutter test
dart test -C packages/meshcore_protocol
```

On this Windows machine, dot-source `tool/dev-env.ps1` first
(`. .\tool\dev-env.ps1`) to redirect Flutter's tool state, pub cache and temp
directories under `.tooling/` on `W:`. See the
[working rules](AGENTS.md#environment) for details.

CI's `analyze-and-test` job runs the format, analysis and test steps above on
pull requests and pushes to `main`, along with the protocol package analysis,
and uploads the app's coverage report. CI does not build APKs on pull requests;
the release workflow on tags and manual dispatch is the Android build path.

## Project layout

| Path | What lives there |
| --- | --- |
| [`lib/`](lib/) | Flutter app entry point; `lib/app/` holds the theme, shell and shared widgets |
| [`lib/core/`](lib/core/) | Model, SQLite store, radio controller, BLE transport, notifications, location helpers |
| [`lib/features/`](lib/features/) | Chats, contacts, map, settings, connecting, onboarding, scanning and tools |
| [`packages/meshcore_protocol/`](packages/meshcore_protocol/) | Pure-Dart companion protocol: frames, commands, parsers, session and fake transport; no Flutter dependency |
| [`test/`](test/) | App unit, widget and store tests with protocol-integration fixtures and a fake radio |
| [`docs/`](docs/) | Protocol and store notes, feature designs, design system, ADRs and working guides |
| [`.github/workflows/`](.github/workflows/) | Pull-request checks and tag/dispatch Android releases |

## Releases

Versions follow `vMAJOR.MINOR.PATCH` (with an optional suffix), for example
`v1.5.2` or `v1.6.0-dev.1`. A release owner can push a version tag, or open
**Actions → Release → Run workflow** on `main` and supply `tag`, `abis` and
`aab`.

- `tag` is the version to build, e.g. `v1.5.2`.
- `abis` chooses `arm64-v8a` (default), `armeabi-v7a`, `x86_64`, `universal`
  or `all`. `all` builds all three ABI-specific APKs one at a time, not a
  universal APK or a `--split-per-abi` build.
- `aab` is an optional boolean, off by default, to also build an App Bundle.

The workflow builds signed APKs (and the AAB when requested), writes
`SHA256SUMS`, and publishes a GitHub Release. The version is compiled into the
app; `versionCode` is `10000` plus the workflow run number (starting at 10001),
and every artifact of a release — each APK and the AAB — gets that same code,
so any newer release installs over any older one. The workflow always creates
the release as a **prerelease**. To publish a stable release, promote the
verified prerelease on GitHub by unchecking **Set as a prerelease** and ticking
**Set as the latest release**, then **Update release**. Signing material comes
only from GitHub Actions secrets (`ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`).
A missing keystore fails the release build.

## Documentation

- [Protocol layer](docs/protocol.md) · [Message store](docs/message-store.md) ·
  [Chat thread](docs/chat-thread.md) · [Contact types](docs/contact-types.md)
- [Design system](docs/design-system.md) · [Maps](docs/maps.md) ·
  [Onboarding](docs/onboarding.md) · [Signal info](docs/signal-info.md) ·
  [BLE verification playbook](docs/ble-verification.md)
- ADRs: [protocol layer](docs/adr/0001-own-the-companion-protocol.md) ·
  [dark interface (v1)](docs/adr/0002-dark-only-interface.md) ·
  [SQLite](docs/adr/0003-sqlite-sqflite-fts5.md) ·
  [search without FTS5](docs/adr/0004-search-without-fts5.md) ·
  [notifications](docs/adr/0005-native-notifications.md) ·
  [link ownership and reconnect](docs/adr/0006-link-ownership-and-reconnect.md) ·
  [theme modes and accents](docs/adr/0007-theme-modes-and-accent-colours.md)

ADR-0002 records the original v1 theme decision, superseded for theme modes by ADR-0007.

## Out of scope

- **Cloud accounts and internet bridging** — there is no vendor account,
  internet messaging, global channel or community map; radio traffic stays in
  the mesh.
- **Server-side history** — the companion radio keeps none, and Meshbase does
  not provide a synced history backend.
- **Sender verification for group messages** — the protocol carries no sender
  signature, so channel names remain claimed. Direct-message badges likewise
  must not imply a sender has been verified.
- **Keyed map tile providers** — Meshbase uses public OpenStreetMap tiles and
  shows attribution; there is no tile-provider key or online node-position
  service. Phone location is only a local helper for the **my location** marker
  and the radio's advertised-location picker; node positions otherwise come
  from radio or advert reports.

## Contributing

Use a branch and pull request. Read [AGENTS.md](AGENTS.md) for the working rules,
including the clean-room protocol constraint, evidence requirements and the
format/analyze/test gate before asking for review.

For a failed development build, dispatch Release on main with the original
dev tag and optional `dev_source` set to the full commit ID. The workflow
accepts only the latest 50 first-parent commits on main for this option.
The release tag identifies the application source, while the workflow
comes from main. Never reuse a published version.
