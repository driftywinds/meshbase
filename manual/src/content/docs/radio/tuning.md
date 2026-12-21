---
title: "Tune the radio"
description: "Compare the local network settings, edit frequency and modulation, and check power and client repeat."
sidebar: { order: 3 }
---

Open **Settings → MeshCore**. The **Radio** section shows a summary. To edit values, connect the radio and scroll to **Tools → Radio settings**. The controls apply to the companion attached to this phone.

:::tip[Save a way back]
Before changing anything, tap **Tuning profiles → Save current tuning**. Give it a recognisable name such as *Home before trip*. Record TX power and path hash mode separately. See [profiles and presets](/radio/profiles/) for exactly what a profile restores.
:::

![Radio settings showing tuning profiles, frequency, bandwidth, spreading factor, coding rate and device time](/screens/radio-settings.webp)

*Compare the four tuning values with a working radio before changing power.*

## Compare two radios

Ask someone on the intended mesh for their frequency, bandwidth, spreading factor and coding rate. Compare all four on the screen. A shared channel name alone cannot make differently tuned radios hear one another.

| Row | What to enter in the editor |
| --- | --- |
| **Frequency** | Decimal MHz from 150.000 through 2500.000. Meshbase rounds to the nearest kHz. |
| **Bandwidth** | Decimal kHz from 7 through 500. A profile showing 62500 Hz corresponds to `62.5` here. |
| **Spreading factor** | Integer 5–12. Enter `7` for SF7. |
| **Coding rate** | Integer 5–8. The editor also accepts the displayed form, for example `7/5` for a value of 7. |
| **TX power** | Whole dBm from −9 to the maximum reported by the board. If the maximum is unavailable, check the board before setting power. |

These are input limits. They do not establish which settings work on your hardware or on a particular network.

1. Tap one setting and check the current value and units in its dialog. Replace the value and save it.
2. If **Change radio parameters?** appears, review the change. **Apply parameters** writes to the radio. **Cancel** leaves the change unapplied.
3. Check the displayed result before changing the next setting. With manual edits, the radio can temporarily have a mix of old and new values. A saved profile applies the four tuning fields together with client repeat.
4. Check with a known node on the target mesh. The radio applies tuning immediately. Your Bluetooth connection can remain healthy while mesh traffic goes quiet.

:::caution[An interrupted write can still take effect]
If Meshbase says it could not confirm the new parameters, reconnect and read the radio settings first. Reapplying blindly can obscure which setting changed. Use your saved profile to return to the previous network.
:::

## Client repeat

On firmware code 9 or newer, **Client repeat** controls repeating on this companion. It does not configure a separate repeater contact.

1. Look under **Network → Allowed repeat frequencies**. Check the target frequency against the ranges reported by your radio.
2. Toggle **Client repeat** in the Radio section. Meshbase checks the resulting frequency whenever the new configuration has repeat enabled, including profile changes.
3. If no ranges are reported or the target falls outside the ranges, leave repeat off. If repeat is already enabled, switch it off before retuning to a frequency outside those ranges.

## Advanced timing controls

**Advanced → Tuning parameters** edits a different pair of values from the tuning profiles. The field expects `RX delay,airtime factor` in milli-units. The first number accepts 0–20000 and the second accepts 0–9000. Record both existing numbers first. Enter both again even when changing just one. Save and check the values read back from the radio. If the row shows a dash, reconnect and read it again before editing.
