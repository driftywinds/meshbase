---
title: "Record coverage and compare heatmaps"
description: "Match incoming packet logs to phone fixes, inspect individual observations and compare received power and signal quality across sessions."
sidebar: { order: 6 }
---

Use **Map → Field layers → Coverage session** to answer “Where did this radio receive packets during this trip?” The recorded position is the phone’s location near reception. Keep the phone and companion together for a useful comparison.

## Record a session

1. Connect the radio and check that Android location services are on. For a trip without Internet, [select a downloaded map](/maps/offline-maps/) covering the area.
2. Open **Coverage session** and tap **Start recording**. Allow foreground location access. Keep the recorder visible.
3. Wait for GPS updates and watch the sample count. Meshbase records a sample when the companion supplies an incoming packet log and the phone has a valid location fix no more than 30 seconds old.
4. Tap **Stop recording**, then **Save … samples on phone**. The button shows your count. Choose **Discard** to drop the unsaved measurements.

![Coverage sessions before the first recording, with Start recording and no saved sessions](/screens/coverage-start.webp)

Recording stops when the app leaves the foreground, updates stop or the session reaches **500 samples**. Leaving the page discards unsaved points. Save the current session before starting another.

The log stores phone position, reported accuracy, fix time, reception time, received signal strength (RSSI) and signal-to-noise ratio (SNR). It omits packet contents. The recorder does not transmit probe packets.

## Inspect individual observations

Open **Coverage session** again. Tap a saved session’s **Show on map** row, then browse the points under the coverage layer. Select a point to center the map. Compare the fix and reception times, particularly if you were moving quickly.

A recent fix can still be imprecise. For example, a fix taken 20 seconds before reception may describe a different stretch of road. Its reported accuracy describes uncertainty at fix time and cannot account for your movement since then.

## Read the heatmap

1. In **Coverage sessions**, tap **Coverage heatmap**. It opens with the newest saved session.
2. Choose **RSSI** for received power in dBm or **SNR** for the signal relative to background noise in dB. Read the current color legend. Values beyond its ends use the end colors.
3. Tap a cell to inspect the averages, number of observations, largest reported location uncertainty and most recent reception time. Cells are roughly 100 metres across.
4. Select an earlier session to compare it with the latest one at the same location. The view stays in place so you can tap the same cell. Use **Fit session** if the recording was made elsewhere.

| Reading | How to interpret it |
| --- | --- |
| RSSI | −85 dBm is stronger received power than −105 dBm. This does not tell you how noisy the area was. |
| SNR | A higher value means the signal stood out more relative to noise. A negative value is possible even on a received packet. |
| Sample count | A cell with one observation provides less evidence about variation than one with many observations. |

:::caution
A blank cell means there are no samples there. The log cannot count packets you missed or identify how many transmissions you should have heard. A stronger cell does not guarantee a reply or predict delivery. Location uncertainty can also put a sample in a neighboring cell.
:::

## Repeat a route and troubleshoot gaps

For a useful comparison, walk the same route with the phone and antenna in similar positions. Try changing one thing, such as antenna placement. Compare counts and location uncertainty alongside the averages. Traffic can change between recordings.

- **Waiting for GPS updates** — check location permission and service availability. Wait for an updated fix.
- **No packet samples** — confirm the radio is connected and supplying receive logs. A phone fix or Bluetooth signal by itself cannot create a coverage sample.
- **Session row unavailable** — stop recording and save or discard any pending samples before choosing a session.
- **No background detail** — check your selected map’s extent. A live map can request online tiles for the recorded area.

To remove a session, tap **Delete session** beside its row and confirm **Delete**. Hiding the map layer alone keeps the saved log.
