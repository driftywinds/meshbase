# Meshbase 2.0.2 screenshot checklist

Checked items have a published illustration in the guide. Some show a simpler state than the optional example described below. Start with **01, 02, 07 and 14** if you have safe examples. Send numbered PNGs or original-quality JPEGs, using 08a and 08b for multiple views. Skip unavailable or protected screens. There is no need to reset, unpair, change a working configuration, buy equipment or generate radio traffic for a screenshot.

## Capture guidelines

- Use a consistent Android portrait size and theme, preferably Meshbase dark with the default green accent. Include the app bar and bottom buttons. Avoid stitched screenshots for long screens.
- Use fictional names, sample messages and public demonstration map areas. Turn off notification previews. Crop or cover identifiers and unrelated notifications with opaque rectangles **before uploading**.
- Never send sensitive screens, QR codes, channel credentials, private keys, PINs, passwords, tokens, live coordinates, private routes, radio addresses, personal photos or real conversations. Check the full image including status bar, clipboard suggestions and maps.
- Send the screenshots privately for review. Only approved, cropped and sanitised images should enter Git. Images and captions must be suitable for public distribution.

## First batch · Essential walkthroughs

- [ ] **01 · Set up your radio → Choose radio settings** — Show the preset choices and Radio reports before applying anything. [Guide](src/content/docs/start/first-radio.md)

- [ ] **02 · Bluetooth connection screen** — One test companion in the discovered list. Cover hardware addresses. [Guide](src/content/docs/radio/bluetooth.md)

- [x] **03 · Chats home** — Pinned chat, Public, a direct chat and a nonzero Unread count. Use sample messages. [Guide](src/content/docs/chats/inbox.md)

- [x] **04 · Direct chat** — A short conversation, one reaction badge and a multiline draft. Show the byte count, Attach and Send. Hide the keyboard if it covers the example. [Guide](src/content/docs/chats/compose.md)

- [x] **05 · Chats → Outbox** — Pause a test queue with a numbered multipart draft. Show progress or waiting reason. Cancel the test before resuming. [Guide](src/content/docs/chats/outbox.md)

- [x] **06 · Contacts** — Mixed sample chat, repeater and sensor entries with the sort controls. Hide identifiers. [Guide](src/content/docs/contacts/directory.md)

- [ ] **07 · Map** — A selected test marker and its details card. Pan to a public example area away from your location. [Guide](src/content/docs/maps/map-basics.md)

- [x] **08 · Map → Offline maps** — Expand Medium area · Standard to show the estimated area, tile count and detail choices. [Guide](src/content/docs/maps/offline-maps.md)

- [ ] **09 · Settings → MeshCore → Manage → Field mode** — Top of the dashboard: Connection card, voltage line, Mesh activity and Get location. Leave the fix cleared. [Guide](src/content/docs/maps/field-mode.md)

- [x] **10 · Settings → MeshCore → Diagnostics → Meshbase Insights** — Mesh health and the first delivery summary with sample history. [Guide](src/content/docs/insights/health.md)

- [x] **11 · Meshbase Insights → Troubleshoot** — Expand the guidance with a quiet history or waiting test message and show the suggested action. [Guide](src/content/docs/insights/troubleshooting.md)

- [x] **12 · Signal info** — Bluetooth strength, latest LoRa readings and voltage from a connected companion. [Guide](src/content/docs/insights/signal.md)

- [x] **13 · Settings → MeshCore → Manage → Radio settings** — Show frequency, bandwidth, SF and coding rate. Hide node identifiers. [Guide](src/content/docs/radio/tuning.md)

- [ ] **14 · Sensor → Telemetry history** — A selected measurement and a chart with several samples. Remove locations. [Guide](src/content/docs/telemetry/readings.md)

- [ ] **15 · Settings → App → Chats** — Text size, delivery display and App font, with the restore icon if available. [Guide](src/content/docs/settings/appearance.md)

- [x] **16 · Settings → App → Backup and restore** — Section choices and both buttons, before opening a file or passphrase prompt. [Guide](src/content/docs/settings/backups.md)

## Second batch · Connection and conversations

- [ ] **17 · Connection options** — USB and TCP choices. Hide endpoints, saved addresses and device names. [Guide](src/content/docs/radio/manual-links.md)

- [x] **18 · Tuning profiles** — India (Meshbase) comparison before applying. Keep current settings. [Guide](src/content/docs/radio/profiles.md)

- [ ] **19 · Node settings** — Advert or position options with location removed. [Guide](src/content/docs/radio/identity.md)

- [ ] **20 · Session flood scope** — Selection controls only. Conceal private names and values. [Guide](src/content/docs/radio/network.md)

- [x] **21 · Contact → Node tools** — A route discovery or trace result, using test nodes. Do not transmit just for a screenshot. [Guide](src/content/docs/contacts/tools.md)

- [x] **22 · Chats → Unread** — A filtered list with a reminder or pinned entry and the return action. [Guide](src/content/docs/chats/inbox.md)

- [x] **23 · Chat insertion menu** — Open + inside the typing pill, showing templates, sharing and coordinate choices. [Guide](src/content/docs/chats/compose.md)

- [x] **24 · Incoming message** — Hold a sample text to show the six reaction choices. [Guide](src/content/docs/chats/reactions.md)

- [x] **25 · Chats → Search messages** — A harmless query with two results and a date or starred filter. [Guide](src/content/docs/chats/search.md)

- [ ] **26 · Channel info** — Header and local channel actions. Never show a QR code, key or invitation. [Guide](src/content/docs/chats/channels.md)

- [ ] **27 · Channel info → Message retention** — A 30-day preview before confirming. Cancel to avoid deleting history. [Guide](src/content/docs/chats/filters.md)

- [x] **28 · Settings → App → Message filters** — Review an example hidden message with its available actions. [Guide](src/content/docs/chats/filters.md)

- [x] **29 · Contacts → Archive** — Radio slots and a Local only test entry with Restore visible. [Guide](src/content/docs/contacts/directory.md)

- [x] **30 · Contacts → Heard → Node watchlist** — Two sample entries with one alert bell enabled. Cover key fragments. [Guide](src/content/docs/contacts/heard.md)

- [x] **31 · Repeater details** — Node tools and Admin before login. Hide identifying information. [Guide](src/content/docs/tools/remote-admin.md)

## Third batch · Field tools and diagnostics

- [ ] **32 · Field mode → Phone location** — Show accuracy, fix time and Save private waypoint. Cover the coordinates completely or use a simulated fix. [Guide](src/content/docs/maps/field-mode.md)

- [x] **33 · Offline maps → Save region** — Empty HTTPS link and Region name inputs with the trimmed trusted-source helper and the buttons visible. [Guide](src/content/docs/maps/imports.md)

- [x] **34 · Map → Field layers** — Layer controls or trace replay with a candidate and an unresolved hop. [Guide](src/content/docs/maps/layers-and-paths.md)

- [x] **35 · Trails** — A synthetic GPX trail and the import/export actions. No personal routes. [Guide](src/content/docs/maps/trails-and-drawings.md)

- [x] **36 · Drawing a boundary** — An unfinished example polygon with crosshair and editing controls. [Guide](src/content/docs/maps/trails-and-drawings.md)

- [ ] **37 · Coverage heatmap** — A cell selected while comparing two sample sessions, with the legend visible. [Guide](src/content/docs/maps/coverage.md)

- [x] **38 · Terrain profile** — An example profile with a clearance result and experimental label. [Guide](src/content/docs/maps/terrain.md)

- [ ] **39 · Compare readings** — Two nodes on the same metric and time axis, preferably temperature. [Guide](src/content/docs/telemetry/compare-export.md)

- [ ] **40 · Sensor alert** — Thresholds and a missing-reading interval before saving. [Guide](src/content/docs/telemetry/alerts.md)

- [ ] **41 · Statistics → Live radio trends** — At least three samples, with the noise and voltage summaries. [Guide](src/content/docs/insights/statistics.md)

- [x] **42 · Contact → Delivery insights** — Experimental prediction and How the estimate works. Insufficient history is fine. [Guide](src/content/docs/insights/delivery.md)

## Fourth batch · Advanced and Android controls

- [ ] **43 · LoRa nearby scan** — Existing results showing responses and recently heard entries. [Guide](src/content/docs/tools/nearby.md)

- [ ] **44 · Admin actions** — An authorised sample node after login. No passwords or command output. [Guide](src/content/docs/tools/remote-admin.md)

- [ ] **45 · Custom variables** — List of variable names. Cover all sensitive values. [Guide](src/content/docs/tools/console.md)

- [ ] **46 · Advanced tools** — The menu before any payload entry, signing or sending. [Guide](src/content/docs/tools/packets.md)

- [x] **47 · Settings → App → Notification rules** — Quiet hours and cooldown controls with sample times. [Guide](src/content/docs/settings/notifications.md)

- [ ] **48 · Settings → App → Main tab toolbar** — Enabled icons and drag handles. [Guide](src/content/docs/settings/appearance.md)

- [ ] **49 · Android launcher** — Hold the Meshbase icon to reveal shortcuts. Crop unrelated personal items. [Guide](src/content/docs/settings/android.md)

- [x] **50 · Settings → MeshCore → Maintenance** — Only the menu of available actions. Do not open an identity, PIN or reset dialog. [Guide](src/content/docs/settings/maintenance.md)

## Recapture after the 2026-12-22 UI review

These screens changed. Published captures still show the earlier layout. Recapture them with the same states and the [capture guidelines](#capture-guidelines).

### Chats

- **03 · Chats home** (`chats/inbox.md`, `inbox.webp`) — chat rows with the timestamp on the title line, the favourite star beside the name and the tightened section spacing.
- **22 · Chats → Unread** (`chats/inbox.md`, `unread.webp`) — the filtered list with the updated row layout and section spacing.
- **23 · Chat insertion menu** (`chats/compose.md`, `insert.webp`) — the **Quick replies** heading and **Edit** button in place of the old settings sentence.
- **24 · Incoming message** (`chats/reactions.md`, `reactions.webp`) — the long-press sheet with reactions and preview first, pinned actions, then the shortened facts.

### Contacts and nearby scan

- **06 · Contacts** ([guide](src/content/docs/contacts/directory.md)) — Contact
  list at a phone width: the type chip, location pin and favourite star now
  share the wrapping status line, and the star uses the favourite colour. Use
  mixed sample chat, repeater and sensor entries with the sort controls; hide
  identifiers.
- **21 · Contact → Node tools** ([guide](src/content/docs/contacts/tools.md)) —
  A connected chat contact's page from the hero down: name, type, age and
  route; Message; Delivery insights; Node tools; the compact Details rows; and
  Reset path and Remove contact last. Use test nodes and do not transmit just
  for the capture.
- **31 · Repeater details** ([guide](src/content/docs/tools/remote-admin.md)) —
  A repeater before login: the note is followed directly by the Admin card
  (Log in), then Node tools and Details. Hide identifying information.
- **43 · LoRa nearby scan** ([guide](src/content/docs/tools/nearby.md)) —
  Existing results showing Answered scan and Recently heard with the shortened
  one-sentence notes above each card.

### Map and Field mode

The Field mode illustrations (09 and 32) were removed because that screen changed completely.

- **08 · Offline maps** — Medium area · Standard (z13), options expanded and center hidden, with the trimmed download and detail copy.
- **09 · Field mode → top** — Connection card (link, radio name, normal-size battery line with its reading age and Refresh voltage), Mesh activity, then Phone location with the filled Get location button. Leave the fix cleared and hide the radio name.
- **32 · Field mode → Phone location** — After Get location: coordinates hidden, reported accuracy, fix time, outlined Save private waypoint and Share coordinates, and the filled Update location button.
- **33 · Save region dialog** — Trimmed trusted-source helper, empty HTTPS link, Region name and Map attribution fields with the buttons visible.
- **34 · Field layers** — Sheet with the new “Local snapshots. Toggle a layer off and on to refresh. Shared coordinates are unverified.” line and the switches visible.
- **35 · Trails** — Empty Trails screen with the trimmed GPX import line, Record trail and Import GPX.
- **38 · Terrain profile** — Trimmed estimate and elevation-tile copy, Start and End positions, antenna heights and Add HGT tile.
- **Coverage sessions start** (on the [Coverage guide](src/content/docs/maps/coverage.md)) — Before the first recording: foreground-only intro, Start recording and No saved sessions.

### Settings and diagnostics

- [ ] **51 · Settings → App** — Top of the App tab: logo, Notifications, Appearance (Theme, Accent, App font) and Chats (Message filters, Delivery status display, Text size, Open keyboard, Capitalize sentences, Quick replies). Replaces 15.
- [ ] **52 · Settings → App → Main tab toolbar** — Updated rows with short hints and normal-size menu icons, showing checkboxes, drag handles and menus. Replaces 48.
- [ ] **53 · Settings → MeshCore** — Connection card, then Manage, Device, Radio, Battery & storage, Network, Diagnostics and Maintenance. Show the battery row labelled as the last device-info reading. Hide identifiers.
- [ ] **54 · Settings → MeshCore → Diagnostics → Statistics** — Battery in volts, uptime and TX/RX airtime as durations, with every packet counter. No existing item.
- [ ] **55 · Signal info** — Three groups with the updated battery provenance ("last device info read") and shortened caveats. Replaces 12.
- [ ] **56 · Settings → MeshCore → Diagnostics → Meshbase Insights** — Mesh health and first delivery summary with the shortened explanations. Replaces 10.
- [ ] **57 · Meshbase Insights → Troubleshoot** — Expanded guidance with the shortened one-sentence suggestions. Replaces 11.
- [ ] **58 · Settings → MeshCore → Diagnostics → Advanced tools** — The updated one-sentence banner and menu before any payload entry. Replaces 46.
- [ ] **59 · Statistics → Live radio trends** — At least three samples with the shortened intro and memory-only caveat. Replaces 41.
- [ ] **60 · Settings → MeshCore → Manage → Radio settings** — Network Auto-add row in words (for example `Chat, repeater · up to 1 hop`) and Advanced Tuning parameters row with `RX delay` and `airtime factor` labels. Hide identifiers. Supplements 13.
