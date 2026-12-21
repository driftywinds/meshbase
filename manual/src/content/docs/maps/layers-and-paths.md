---
title: "Use field layers and replay paths"
description: "Create private waypoints, view shared coordinates and sensor locations, and inspect observed radio paths without guessing hop positions."
sidebar: { order: 4 }
---

Open **Map → Field layers** using the stacked-layers button near the lower right. Close any open marker card first. Field layers work over live or downloaded maps. They are independent of [node filters](/maps/map-basics/).

![Field layers panel with switches for choosing which locations appear on the map.](/screens/layers.webp)

*Turn on Private waypoints to see your saved pins or add a new one.*

## Save a private waypoint at the map center

1. Pan to the point you want to mark. Zoom in to place it accurately.
2. Open **Field layers** and turn on **Private waypoints**.
3. Under **Name a pin at map center**, check the coordinates. If they are wrong, close the sheet, move the map and return.
4. Enter a name of up to 60 characters, such as **West gate**, and tap **Save private waypoint** beside the field.
5. Expand **Browse private waypoints**. Tap the name to center the map there. To remove a saved pin, use its delete icon and confirm.

These waypoints stay on this phone and remain available across radio changes. Hiding the layer keeps the pins. To save where you are standing without positioning the map, use [Field mode](/maps/field-mode/).

## Choose other points to display

Turn on a layer, check its point count, then expand **Browse** for that layer to inspect the labels and coordinates. Tap a point in the list to center the map. Most layers take a snapshot when you enable them. Turn a layer off and back on to pick up new data.

| Layer | What appears |
| --- | --- |
| **Shared coordinates** | Up to 250 exact coordinate pairs in received, loaded contact and channel messages. |
| **Adverts in the last hour** | Plotted contacts with a reported advert time less than an hour old. The radio’s own marker is excluded. |
| **Telemetry GPS** | The latest retained GPS entry for each known contact and the current radio, where the position is valid. [Request telemetry](/telemetry/readings/) to collect new data. |
| **Coverage session** | Positions where the phone and companion recorded incoming packets. See [coverage sessions](/maps/coverage/). |
| **Observed paths** | Numbered candidate positions for hops in one saved trace reply. |

For **Shared coordinates**, a received message containing only `12.97160, 77.59460` or `geo:12.97160,77.59460` can produce a pin. A message such as `Meet at 12.97160,77.59460` has extra text and will not match. Outgoing messages do not populate this layer.

:::caution
A coordinate in a message is a claim. A channel sender name can be spoofed. Check important locations with the sender before relying on a pin. Opening a location on a live map can also request online tiles for that area.
:::

## Obtain a trace from a contact

A trace is a radio measurement. The map can replay a saved reply without transmitting another request.

1. Connect the companion and open **Contacts → a saved contact → Node tools**.
2. Check whether the contact has a known path with at least one hop. A direct path has no intermediate hops to trace. If you need a route, tap **Discover path** and review **Out path** and **In path**.
3. When an outbound path is returned, **Use this path** writes it to the radio. Choose **Cancel** to leave the existing route alone.
4. Tap **Trace path**. A completed reply shows hop count, path hashes, signal-to-noise ratios (SNR) for the hops and **SNR to node**. Meshbase saves the result locally for this radio.

**Advert path** is a separate tool. It asks the radio for a cached advert reception path and receipt time. That information can be unavailable and need not match the configured outbound path. **Reset path** changes the contact’s route. To remove saved trace results, use the history control below.

## Compare and replay traces

1. On **Map → Field layers**, enable **Observed paths**. The browser holds up to 30 recent trace replies for this radio.
2. Expand two traces to compare the hop order, hashes and SNR readings. Compare the final SNR separately from intermediate readings.
3. On a trace with a known candidate position, tap **Show numbered hops**. Use **Previous hop** and **Next hop** to step through the reply. **Center on candidate** focuses a position when available.
4. Tap **End replay** to close the controls and keep the numbered pins. Turn off **Observed paths** to hide them. **Clear trace history** asks before deleting all saved traces for this radio.

:::tip
A trace contains short hop identifiers and measurements. Meshbase looks for a unique matching contact and uses its **current** reported position. Even a unique candidate can be wrong. If hop 2 is ambiguous, the replay can show its SNR while the map stays still. Pins 1 and 3 do not establish a direct link between those locations.
:::

For a manually planned line or boundary, open [Drawings](/maps/trails-and-drawings/). To estimate how terrain might affect a possible link, use the experimental [terrain profile](/maps/terrain/).
