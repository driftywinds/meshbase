<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/meshbase-logo-light.svg">
    <source media="(prefers-color-scheme: light)" srcset="assets/meshbase-logo.svg">
    <img src="assets/meshbase-logo.svg" width="132" height="132" alt="Meshbase logo">
  </picture>
</p>

<h1 align="center">Meshbase</h1>

<p align="center">A modern Android client for MeshCore mesh radios — chat, configure and tinker.</p>

<p align="center"><strong><a href="https://meshbase-cv1.pages.dev/">Read the Meshbase user manual</a></strong></p>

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
[style sheet](docs/style-sheet.md) and
[design system](docs/design-system.md).

## Features

| What you want to do | How Meshbase helps |
| --- | --- |
| **Send a burst of messages** | The outbox sends in order as the radio becomes available. Long texts split into numbered parts with a notice and a delivery status for each part. |
| **Catch up quickly** | Open **Unread**, jump to the first unread message, or search offline by date, sender and conversation. Pin chats, archive quiet ones and star messages to keep. |
| **Coordinate in the field** | Swipe to reply, use editable templates, share a public contact card or coordinates, and tap a location to preview it on the map. |
| **Plan for lost coverage** | Save a map region, record waypoints and coverage, and compare observed paths. Keep contacts in a phone directory even when the radio is full. |
| **Investigate a missing reply** | [Meshbase Insights](docs/insights.md) shows recent activity, connection drops and direct-message acknowledgement times. **Signal info** separates the Bluetooth link from the radio’s LoRa readings. |
| **Make it yours** | Choose colours and chat text size. Reorder toolbar icons or import, preview and reset a font in **Settings → App → Appearance → App font**. |

<details>
<summary><strong>Chats, reactions and notifications</strong></summary>

- Send direct messages, join public or private channels and keep CLI transcripts separate. Drafts survive restarts except in the CLI. Check the UTF-8 byte counter as you type, or tap **Read together** on a complete incoming multipart message.
- **Sent** means the radio accepted the message. **Acknowledged** means Meshbase matched a direct-message acknowledgement. Neither confirms that someone read it. Inspect failed sends in the outbox before retrying.
- Long-press a message to react. [Reactions](docs/chat-thread.md#radio-reactions) use radio airtime and can appear as text in other clients. Removing a sent reaction is **Meshbase-only** and works on a best-effort basis.
- Tap a joined hashtag to switch channels. Use mentions, mute conversations, hide notification previews or reply from an Android notification. [Message filters](docs/message-store.md#message-filters) let you review hidden messages before restoring or discarding them.
- [Channel retention](docs/message-store.md#channel-history-retention) defaults to keeping everything. Automatic deletion also covers unread and hidden messages. Starred messages and active sends are protected.

</details>

<details>
<summary><strong>Contacts, maps and sensors</strong></summary>

- Add saved or heard nodes to a [local watchlist](docs/node-watchlist.md) and choose which advert alerts to receive.
- In a chat contact’s [Delivery insights](docs/insights.md), optionally estimate the likelihood of an acknowledgement from recent conversation history. Delivery predictions are **Experimental** and off by default.
- Scan a contact QR code, import an advert or enter a public key. Organize contacts with private names, groups, notes and favourites. **Heard devices** includes unsaved nodes.
- Open [Field mode](docs/field-mode.md) for large controls, radio voltage, recent adverts, favourites and one-tap private waypoints from a phone location fix.
- Find nearby repeaters and sensors, trace a route and inspect signal quality at each hop. Compare two nodes’ telemetry on one timeline, set thresholds and export CSV. Readings may include locations.
- Search and filter markers on OpenStreetMap. Your phone’s location stays separate from reported node positions.
- [Save an area](docs/maps.md#offline-vector-regions) at your preferred detail level or import GeoJSON and raster MBTiles. Downloads share nearby tile coordinates with OpenFreeMap.
- [Record a trail](docs/maps.md#local-trails), exchange GPX files and draw private routes, boundaries, circles and notes.
- Compare [coverage heatmaps](docs/coverage-heatmap.md) from two outings. Use local elevation files to check [terrain profiles](docs/terrain.md) (Experimental).

</details>

<details>
<summary><strong>Radio setup and advanced tools</strong></summary>

- Open **Settings → MeshCore → Diagnostics → Statistics → Live radio trends** to graph the connected radio’s noise floor and battery voltage. Start sampling to collect readings about every 10 seconds. Sampling stops when you leave the screen or lose the connection. The last 120 readings stay in memory until you close the screen or start again.
- [Guided setup](docs/onboarding.md) lets you keep current settings, select a preset or tune manually. Skipping setup writes nothing. Meshbase can reconnect to a remembered Bluetooth radio and maintain the connection in the background.
- Preview, share and import tuning profiles. Configure power, repeat, adverts, path hashes and flood scopes where supported. Share channels by QR code after screen-lock verification. Reviewing a QR region scope leaves radio-wide settings unchanged.
- Inspect packet counters, radio activity and battery voltage. Manage repeaters, sensors and rooms through their admin consoles. The radio’s own CLI requires firmware code 14 or newer. [Advanced tools](docs/protocol.md) include binary requests, channel data, signing and raw packets.

</details>

<details>
<summary><strong>Local storage, backups and privacy</strong></summary>

- Read the [privacy policy](https://meshbase.drifty.win/reference/privacy/) for what stays on your phone and what leaves it.
- Android automatic backup and device transfer are disabled. Choose what to include in an [encrypted backup](docs/backup.md) for the same radio. Keep the passphrase separately. Backups exclude radio credentials, private keys and channel configuration.
- Private-key export requires the phone’s screen lock and blocks screenshots. Remembered admin passwords use Android Keystore-backed storage after successful login.
- Channel sender names can be spoofed. The companion protocol supplies no signature for Meshbase to verify a direct sender either.

</details>

## Screenshots

Screenshots of the app are coming soon.

<!-- Intended shots: chat thread; chats list; contacts; map; radio settings.
     add docs/screenshots/*.png here -->

## Install

### Google Play (closed testing)

Meshbase is in closed testing on Google Play. Use the same Google account for
every step:

1. Join the Google Group [meshbase-closed-testing@googlegroups.com](https://groups.google.com/g/meshbase-closed-testing).
2. Open the [testing page](https://play.google.com/apps/testing/com.dw.meshbase) and tap
   **Become a tester**.
3. Follow the link on that page to install Meshbase from Google Play.

If the page says the app isn't available, check that you joined the group with
the Google account you are signed in with. A new membership can take a while to
be recognised.

### APK from GitHub

Download an APK from the [Releases page](https://github.com/driftywinds/meshbase/releases).
Releases marked **stable** are the latest promoted build; a suffix such as
`-dev.N` marks a prerelease.

### Radio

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

For user-facing text or a new language, follow the
[localization guide](docs/localization.md) for Flutter and native Android.

There is deliberately **no Android SDK on the development machine**: APKs are
built in GitHub Actions. The local gate is:

```powershell
flutter pub get
flutter gen-l10n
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

- [Meshbase user manual](manual/README.md) · [Set up your first radio](manual/src/content/docs/start/first-radio.md) · [Troubleshooting](manual/src/content/docs/insights/troubleshooting.md)

- [Protocol layer](docs/protocol.md) · [Message store](docs/message-store.md) ·
  [Chat thread](docs/chat-thread.md) · [Contact types](docs/contact-types.md)
- [Style sheet](docs/style-sheet.md) · [Design system](docs/design-system.md) ·
  [Maps](docs/maps.md) ·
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

## AI disclosure

The maintainer used OpenAI Codex to write and review code, develop tests,
and prepare documentation, including the [user manual](manual/README.md).
The maintainer directs development and tests Meshbase on Android with
MeshCore radios.

## Contributing

Use a branch and pull request. Read [AGENTS.md](AGENTS.md) for the working rules,
including the clean-room protocol constraint, evidence requirements and the
format/analyze/test gate before asking for review.

For a failed development build, dispatch Release on main with the original
dev tag and optional `dev_source` set to the full commit ID. The workflow
accepts only the latest 50 first-parent commits on main for this option.
The release tag identifies the application source, while the workflow
comes from main. Never reuse a published version.
