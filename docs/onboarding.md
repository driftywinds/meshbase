# Guided first-run onboarding

Issue #138 (section D of map #132) adds a guided first-run flow. Research #134
settled what can be said truthfully and which commands already exist.

## Flow

1. **Connect Bluetooth** — the existing `ConnectPage` scanner and handshake.
   It has no main-tab toolbar. This step is shown whenever the radio is not
   connected, including resuming a saved step after a restart.
2. **Radio settings** — choose one of four offline starter presets, `Keep
   current` (no write), or `Custom…` (opens the normal Radio settings page and
   its network-change confirmation). The current radio-reported values are
   always visible so the user can compare after a write. `Apply preset` opens
   the same network-cutoff confirmation as Settings → MeshCore → Manage → Radio settings (local mesh/current
   network risk, Bluetooth stays connected, firmware applies immediately
   without reboot/flash, firmware bounds are not regulatory approval); Cancel
   sends no `CMD_SET_RADIO_PARAMS` frame, Confirm sends it once.
3. **Name this node** — 1–31 UTF-8 bytes. The radio preset is applied on the
   previous step, so the zero-hop advert sent after the name write goes out on
   the new settings. `Keep current` advances without a write.
4. **Join/ensure Public channel, or add a first contact (optional)** — every
   channel slot is read first; Public is only added to a provably empty slot.
   `Add a first contact` pushes the existing `ContactEditPage` form.
5. **Finish** — marks onboarding complete in app metadata only.

No onboarding step carries `MainTabToolbar`. `Skip setup` (or the connect
screen's "Continue without a radio") persists a skip and **sends nothing to the
radio**; every radio write is an explicit button on its own step.

## Offline starter presets

India (Meshbase) is an additional local choice at 867.200 MHz, BW 62.5 kHz,
SF7 and CR5, based on the project radio in `test/fixtures.dart` and
`docs/ble-verification.md`. It leaves repeat, power and path hash unchanged.
Confirm the local network settings before applying. This choice is separate
from the upstream catalog and makes no regulatory claim.

The four other starter presets come from the static, dated snapshot from research #134
(read from the MeshCore docs on **2026-12-18**, `meshcore-dev/MeshCore`
`room-server-v1.19.0`, commit `a292187`):

| Shown as | Frequency | BW | SF | CR | Path hash |
| --- | --- | --- | --- | --- | --- |
| Australia (Narrow) | 916.575 MHz | 62.5 kHz | 7 | 7 | — |
| New Zealand (Narrow) | 917.375 MHz | 62.5 kHz | 7 | 5 | 2 bytes |
| Portugal 868 | 869.618 MHz | 62.5 kHz | 7 | 6 | — |
| USA/Canada (Recommended) | 910.525 MHz | 62.5 kHz | 7 | 5 | — |

Sources: upstream `docs/radio_presets.md` example entries (Australia, New
Zealand with `network_settings.path_hash_size: 2`, Portugal) and `docs/faq.md`
§2.3 (USA/Canada 910.525 MHz, SF7, BW62.5, CR5). Upstream says presets are
suggestions only, can change and are not legal or network verification, so the
UI says "MeshCore docs snapshot (2026-12-18) plus the Meshbase India preset.
Suggestions only — not a legal, regulatory or network check."

`RadioPreset` / `RadioPresetSource` in `lib/core/radio/radio_presets.dart`
make the list injectable. `MeshcoreDocsRadioPresetSource` is a `const` static
snapshot: there is no HTTP dependency, live fetch or JSON parser in this app
(research #134). `USA/Canada` is described in the FAQ as the current Narrow
recommendation, not as a firmware constant.

## Commands reused and evidence

All writes use the existing protocol client/controller:

- **Radio parameters** — `CMD_SET_RADIO_PARAMS` (0x0B). The firmware validates
  `freq 150000–2500000 kHz`, `bw 7000–500000 Hz`, `sf 5–12`, `cr 5–8`, writes
  preferences, calls `radio_driver.setParams`, and answers OK; it does not
  reboot or flash, and Bluetooth stays up while local RF may be lost
  (`examples/companion_radio/MyMesh.cpp:1415-1450` at
  `meshcore-dev/MeshCore` `room-server-v1.19.0`). The repeat flag is preserved
  from the radio. The app does not treat the bounds as regulatory approval.
- **Read-back** — after the write, `RadioController.refreshSelf()` uses
  `CMD_APP_START` + `CMD_DEVICE_QUERY` + `CMD_GET_BATT_AND_STORAGE` and the app
  compares the returned frequency/bw/sf/cr with the preset. Only a matching
  read-back is called "applied".
- **Path hash** — only when the firmware reports code 10 or newer
  (`RadioDevice.supports(10)`), `CMD_SET_PATH_HASH_MODE` is sent with
  `path_hash_size - 1` (firmware accepts 0..2, `MyMesh.cpp:1495-1503`). New
  Zealand's 2-byte hash maps to mode 1. On older firmware the parameters are
  still applied but the path hash is left unchanged and the UI says so.
- **Node name** — `CMD_SET_ADVERT_NAME` (1–31 UTF-8 bytes) saves the preference
  and answers OK (`MyMesh.cpp:1250-1258`); Meshbase's controller then sends one
  zero-hop self advert. Research #134 noted this advert ordering, which is why
  the preset step precedes naming.
- **Public channel** — `CMD_GET_CHANNEL` (0x1F) is read for every slot reported
  by `DEVICE_INFO` (1, 8 or 40; never hardcoded, per AGENTS.md), including
  empty ones. `planPublicChannel` treats a slot as free only when its name is
  empty **and** all 16 secret bytes are zero; a failed slot read is unknown,
  never free. The well-known Public name/PSK are `"Public"` and
  `8b3387e9c5cdea6ac9e5edbaa115cd72` (`docs/companion_protocol.md` "Channel
  Types"; `MyMesh.cpp:114,991` `PUBLIC_GROUP_PSK`; `docs/faq.md` §4.6; also
  `BaseChatMesh::getChannel`/`setChannel`) — anyone can join it, so it is not a
  private channel. Slot 0 is normally pre-provisioned as Public but is checked
  like any other slot because it may have been repurposed. If a different
  non-empty channel named Public exists it is left untouched; if no slot is
   free or a slot could not be read, nothing is written. `CMD_SET_CHANNEL`
   overwrites the addressed slot with no merge/rollback
   (`MyMesh.cpp:1758-1774`), so the app reads back after writing and never
   writes on a guess. The slot plan is invalidated on every
   disconnect/reconnect and on a radio identity change and re-read; the chosen
   slot is read again immediately before the write and must still have an
   empty name and all-zero secret, or nothing is written.
- **First contact** — optional, through the existing contact editor and
  `GET_CONTACTS` verification path; it is not faked or auto-added.

## Persistence and resume

`AppStore` stores one `meta` row, `onboarding`, independent of `meta.device`:
`stage:connect`, `stage:radio`, `stage:nodeName`, `stage:channel`,
`stage:finish`, `completed` or `skipped`. Unknown values read as absent.

`RadioController.restore()` loads it even when no radio is saved. If the row is
absent, the first-run decision is made once from the store: an install with no
saved device starts at `connect`; an install with an existing saved radio is
treated as already onboarded (`completed`, written back). After that the
displayed step comes only from the persisted onboarding state, never from
`model.device`; a saved or connected radio does not skip the flow, and a skip
or completion survives restarts. The controller persists stage changes via
`setOnboardingStage`, completion via `completeOnboarding`, and Skip via
`skipOnboarding` (app metadata only). There is no radio write in any of those
three methods.

## Honest failures

There is no transaction or rollback for these independent writes, and a
timeout does not reveal whether the frame was applied. The wizard therefore:

- never auto-retries a write; after a radio-parameter or channel failure it
  performs one read-only refresh/re-read (a read, not a resend) and reports
  the observed state;
- distinguishes a read-back mismatch (`onboardingPresetNotApplied`, radio
  still reports different values) from an unconfirmed state
  (`onboardingPresetUnconfirmed`, the read itself failed or timed out);
- reports parameters applied + path hash unsupported/unconfirmed as partial
  success, not full success;
- for a node-name failure, checks whether the read-back shows the name and
  says whether only the advert is unconfirmed; it never re-sends the name or
  advert automatically;
- for a Public-channel write failure, re-reads the slots and only says "added
  and read back" if the well-known PSK is actually present; otherwise it says
  the write was not confirmed and points at Channels. If the write response or
  read-back times out but the later read finds the Public PSK, the observed
  slot is reconciled into the app model/store so Chats has Public too.

Tests: `test/onboarding_plan_test.dart` (snapshot values, tolerant state
parsing/round-trip, Public-channel planner, store/controller persistence and
the existing-radio migration), `test/radio_preset_apply_test.dart` (golden
`CMD_SET_RADIO_PARAMS`/`CMD_SET_PATH_HASH_MODE` frames with a scripted radio
whose read-back follows writes; firmware 9 vs 14; mismatch, failed read-back,
partial path-hash failure and no retries), `test/onboarding_flow_test.dart`
(each step, Skip writes nothing, never overwrite slots, finish persists
completion), and `test/onboarding_test.dart` (app boot, persisted skip,
progress decoupled from a saved radio).

Setup advances after the local progress write succeeds. If saving fails, Retry repeats only that write, including when skipping offline. It does not repeat radio commands.

## Using the India preset later

Settings → MeshCore → Radio → Tuning profiles → India (Meshbase) opens the
same comparison and confirmation as a saved profile. The previous tuning
is available as Before last change. The built-in choice remains independent
of locally saved profiles, even if a saved profile uses the same label.
