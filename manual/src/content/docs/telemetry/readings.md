---
title: "Request and read telemetry"
description: "Request sensor readings from a saved node or your own radio, interpret the graph and manage local history."
sidebar: { order: 1 }
---

Telemetry is a set of measurements a node reports, such as voltage, temperature or position. Start with a single request. One reply can contain several measurements, each with its own sensor channel.

## Ask a saved node for a reading

1. Connect to your MeshCore radio. Open **Contacts** and tap the node’s name.
2. Under **Node tools**, tap **Request telemetry**. This sends a request over the mesh. Wait for a reply before trying again.
3. Read the **Telemetry** result. Look at the units and channel number alongside each measurement. Two temperatures on different sensor channels can come from different probes.
4. Return to **Node tools → Telemetry history**. Tap **Refresh** if the reply just arrived. This reloads the phone’s saved readings without sending another request.

If the node only appears in **Contacts → Heard**, open its details and use **Add to contacts** when available. A received advert alone does not make the node eligible for the contact tools.

:::tip
For the battery voltage of your own companion radio, you can also use [Field mode](/maps/field-mode/). To see all the measurements the companion provides, use **Settings → MeshCore → Diagnostics → Advanced tools → Self telemetry** while connected. **Telemetry history** in the same tools screen opens the companion’s own record.
:::

## Follow one measurement over time

Open the node’s **Telemetry history** and choose a measurement in the graph selector. The large value is the latest reading for that measurement. After a second sample, the chart shows how it changed and the range of recorded values. Scroll to **Received on this phone** for individual reports.

![Telemetry history with a first sample, the measurement selector and a prompt to request another reading for a trend](/screens/reading-history.webp)

For example, request a reading from a garden sensor before watering. Request another afterward. Select the same channel both times, then check the two receipt times before attributing a change to watering.

- Times refer to receipt on this phone. A node can send a measurement it took earlier.
- The graph needs measurements with one numeric value. GPS coordinates and other multi-value entries remain in the reports. A sensor’s Unix timestamp also stays out of the graph.
- Use [Compare readings](/telemetry/compare-export/) for multiple sensors, time ranges and CSV export. To plot a saved GPS reading, open [Field layers](/maps/layers-and-paths/).

## Choose how much to keep

History belongs to the combination of companion radio and reporting node. The default is **250 samples**. Each stored reply counts once, even when it contains multiple measurements.

1. In **Telemetry history**, tap the **History retention** clock.
2. Under **Keep samples**, choose **25**, **100** or **250**. The current setting is marked.
3. If lowering the limit, confirm **Apply** to delete older samples now. Raising the limit later gives future readings more room.

:::caution
**Clear history** permanently removes this node’s saved telemetry and its [sensor alert](/telemetry/alerts/) from the phone. Export any records you still need first. Existing CSV files remain wherever you saved them.
:::

## When a reading is missing

| What you see | What to check |
| --- | --- |
| Request unavailable | Check your radio connection and open a saved contact. |
| No reply | The remote node may be unreachable or may restrict telemetry. Changing local permissions cannot force a remote reply. |
| Empty reply or hexadecimal bytes | The response was empty or Meshbase could not decode its sensor data. Neither creates a usable sample. |
| A result appeared but history is empty | Refresh and verify the selected node and radio. A response identifies its sender by a short key prefix. Meshbase skips storage when that prefix is unknown or matches more than one full key. A storage failure can also leave a live result unsaved. |
| A measurement is missing from the selector | Check the individual reports. A node can omit a sensor in some replies, and only numeric single-value measurements can be plotted. |
