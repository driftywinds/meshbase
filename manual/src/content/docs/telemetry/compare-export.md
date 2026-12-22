---
title: "Compare readings and export CSV"
description: "Overlay up to three measurements from one or two nodes, find gaps and save or copy the original node’s samples."
sidebar: { order: 2 }
---

Open [Telemetry history](/telemetry/readings/) for the node you want to examine, then tap **Compare readings**. The dashboard works with saved samples. It does not request new measurements.

## Compare two sensors

1. Start with **All** to see the available history. The dashboard initially selects up to two measurements.
2. Tap a selected measurement to remove it. Select up to **three** measurements in total. Check each sensor channel and unit.
3. To add a second node, tap **Compare another node**. Choose a node with saved readings from the same companion radio.
4. Meshbase selects a matching pair by measurement type. Check the selected labels. For example, two temperature channels might measure air and enclosure temperature. Change the selections if needed.
5. Choose **24h**, **7d** or **30d** to narrow the time window. Use **Remove comparison** to return to the original node.

![Compare readings with one node, two measurements and Compare another node](/screens/compare-readings.webp)

Matching measurement types share a scale and timeline. Different units need different scales. Two lines at the same height do not necessarily represent equal values.

:::tip
To compare a shaded sensor with one in direct sun, select temperature on each node, choose **24h** and check the times of both series. If only one sensor reported during the hottest hour, a difference in daily maxima cannot tell you how far apart their readings were at that moment.
:::

## Read the gaps

Use **Mark gaps after** to set a threshold of **1, 6, 12, 24, 48 or 168 hours**. The initial threshold is 24 hours. An interval longer than the threshold counts as a gap. **Stale** means the latest reading for that series is older than the threshold.

Read the summary for each selection. It shows the latest value, sample count, minimum, maximum and average. With multiple points, **Change** compares the last value with the first in the selected range. The average gives each sample equal weight. A burst of frequent samples can therefore have a large effect.

Changing the gap threshold only changes this view. Use a [sensor alert](/telemetry/alerts/) for notifications. If a series disappears, return to **All**. If there are no matching numeric measurements, collect the same type of reading on both nodes before comparing again.

## Save a spreadsheet or copy the data

:::caution
Both CSV actions include **all retained samples loaded for the original node**, even when you select one measurement or a short time window. A file can include precise coordinates and timestamps. The comparison node is excluded.
:::

1. Return to **Telemetry history** and tap **Refresh** if you need newer readings. Reopen **Compare readings**.
2. Tap **Save CSV** in the toolbar, check the sample count, confirm **Save CSV** and choose a trusted location in Android’s document picker. The suggested filename is `meshbase-telemetry.csv`.
3. Alternatively, tap **Copy CSV**, confirm and paste the text into your spreadsheet. Other apps may have access to the clipboard.
4. To export the second node, open its own history and repeat the steps. Give each file a distinct name. The CSV omits node names and public keys.

### Understand the columns

| Column | Meaning |
| --- | --- |
| `received_utc` | Phone receipt time in UTC. The dashboard displays local time. |
| `channel` | Sensor channel within the report. This is independent of chat channels. |
| `type` and `kind` | Numeric sensor type and decoded measurement name. |
| `component` and `value` | Component number starting at 1 and its numeric value. Multiple components produce multiple rows. |
| `raw_hex` | Raw bytes for an entry without decoded numeric components. |

For example, one report containing temperature and three GPS components produces four rows with the same receipt time. Filter by type and channel before calculating statistics.
