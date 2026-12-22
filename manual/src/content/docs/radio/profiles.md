---
title: "Presets and tuning profiles"
description: "Save a known configuration, try the India preset, share a profile link and recover previous tuning."
sidebar: { order: 4 }
---

Open **Settings → MeshCore → Manage → Radio settings → Tuning profiles** with a radio connected. A profile contains **frequency, bandwidth, spreading factor, coding rate and client repeat**. Meshbase stores your profiles on this phone under the radio's full public key.

A tuning profile leaves TX power, path hash mode, timing parameters, identity, credentials, flood scope, contacts and channels alone. Use one to move between known networks. Keep a separate record of any other settings you change.

## Save and switch

![Tuning profiles showing Save current tuning, Import profile link and the India preset.](/screens/profiles.webp)

*Save your current tuning before trying a preset so you can switch back later.*

1. Tap **Save current tuning**. Check the summary and enter a unique name of 1–60 characters. **Before last change** is reserved for recovery.
2. To switch, tap a saved profile's name. Compare **Current** and **Profile** line by line, including repeat. Bandwidth appears in Hz in this summary.
3. Choose **Continue**. If the four modulation or frequency fields change, confirm **Apply parameters** in the radio warning. A profile matching the radio already needs no write.
4. Check **Radio settings** after the change. If repeat blocks the switch, inspect [Allowed repeat frequencies](/radio/tuning/#client-repeat). A profile that turns repeat on requires compatible firmware and a permitted range.

### Go back after a switch

Before writing a different profile, Meshbase preserves the current five values as **Before last change**. Tap that entry and confirm to restore them. Applying the recovery entry leaves it available in case the link drops during the write. Another normal profile switch replaces the recovery snapshot. Manual field edits do not populate it.

To remove an entry, tap its **Delete profile** icon and confirm **Delete**. The radio keeps its current settings. Deleting your recovery profile removes that shortcut.

## Starter choices

Guided setup includes these offline choices. The first four are a fixed MeshCore documentation snapshot dated 18 December 2026. The India choice is a Meshbase addition. Compare values with the network you intend to use before applying any choice.

| Starter | MHz | Bandwidth | SF | CR |
| --- | ---: | ---: | ---: | ---: |
| Australia (Narrow) | 916.575 | 62.5 kHz | 7 | 7 |
| New Zealand (Narrow) | 917.375 | 62.5 kHz | 7 | 5 |
| Portugal 868 | 869.618 | 62.5 kHz | 7 | 6 |
| USA/Canada (Recommended) | 910.525 | 62.5 kHz | 7 | 5 |
| India (Meshbase) | 867.200 | 62.5 kHz | 7 | 5 |

New Zealand's setup preset also specifies a two-byte path hash. Tuning profile links do not carry that extra field.

**India (Meshbase)** is also available later in **Tuning profiles**. Tap the built-in entry labelled as a suggestion. Check for **867.200 MHz · 62500 Hz · SF7 · CR 5**. It preserves your current repeat choice, power and path hash. If repeat is on, the target frequency still has to pass the radio's range check. You can cancel at the comparison.

## Share and import

1. Beside a saved profile, tap **Share profile**. Choose a destination in Android. If the share sheet is unavailable, use **Copy link** in the fallback dialog.
2. On the receiving phone, open the `meshbase://profile/v1/…` link with Meshbase. If the messenger displays plain text, copy the whole link, open **Tuning profiles → Import profile link** and paste it into **Profile link**.
3. Compare **Shared tuning** with **Last known tuning**. If Meshbase has no radio identity, connect the intended radio first and reopen the link. Choose a unique **Profile name** and tap **Save profile**.
4. Return to **Tuning profiles** and tap the imported name when you are ready to apply it. Saving the import alone leaves the radio unchanged.

:::caution
The profile name travels with the settings. Avoid private site names if you plan to share the link. Only import from a source you trust. An invalid or unsupported link needs a fresh, complete copy from the sender.
:::
