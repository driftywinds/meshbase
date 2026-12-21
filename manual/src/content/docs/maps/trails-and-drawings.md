---
title: "Record trails, exchange GPX and draw on the map"
description: "Record foreground phone positions, import or export GPX and create local routes, boundaries, circles and notes."
sidebar: { order: 5 }
---

Go to **Map → Field layers**. Choose **Trails** to record or import a sequence of positions. Choose **Drawings** to place points by hand. Both tools keep saved items locally on the phone.

## Record a trail

1. Open **Trails → Record trail**. Review the location notice and tap **Record**. Allow foreground location access if Android asks.
2. Wait for a phone fix. Keep the recorder open and the app in the foreground as you move. Check that the point count grows.
3. Tap **Stop recording**. Choose **Save trail**, review the suggested name or enter one of 1–60 characters, then save. To abandon the draft, choose **Discard trail** and confirm.
4. Find the saved item by its name, point count and distance. Tap **Show on map** to fit the trail. Return to **Trails** and choose **Hide** to remove it from view.

A trail can contain up to 5,000 points. Recording stops at the limit, when the app leaves the foreground or if location updates stop. Save or discard the draft before leaving the recorder. Recording does not send coordinates to your radio.

:::tip
For a short location check, even the first valid fix can be saved. A single point cannot describe a traveled distance. For a named meeting location, a [private waypoint](/maps/layers-and-paths/) may be easier to find later.
:::

## Import a GPX track, route or waypoint

![Trails screen with no saved trails and the Import GPX action available.](/screens/trails.webp)

*Choose Import GPX to open a track without starting a recording.*

1. Open **Map → Field layers → Trails → Import GPX** and select the file.
2. Check the point count and name in **Save trail**. Change the suggested name if needed.
3. Save it and tap **Show on map**. When using a [downloaded map](/maps/offline-maps/), check that the whole track fits inside the saved background.

Use UTF-8 GPX up to **2 MiB**, **5,000 points** and **256 segments**. Each track segment, route or standalone waypoint counts as one segment. For example, 250 standalone waypoints and seven track segments exceed the segment limit even if the file is small. Split the file before importing.

Coordinates must fit the map, within about ±85.05113° latitude and ±180° longitude. Optional elevation must be numeric. If a point includes a time, specify a time zone, such as `2026-07-01T09:30:00Z`. If the import fails, check the GPX structure, file size, point limits and available phone storage.

## Export or delete a trail

Tap **Export GPX** beside a saved trail. Review the notice and tap **Choose file** to select a destination. Meshbase exports a GPX 1.1 track, preserving segment breaks, positions and available elevation and time values. Timestamps are written in UTC. Imported route or waypoint metadata may not survive this conversion. Keep the original file if you need that metadata.

:::caution
An exported GPX file can reveal exact locations, travel times and the start or end of a trip. Check it before sharing. **Delete trail** removes the saved copy after confirmation. It cannot remove independent files you exported.
:::

## Draw a route, boundary, circle or note

![Drawings menu with Route, Boundary, Circle and Annotated point](/screens/drawings.webp)

*Choose Boundary for an enclosed area or Route for an open line.*

Open **Map → Field layers → Drawings** and choose a shape. The sheet closes and a crosshair appears over the map.

| Shape | Place these points | Result |
| --- | --- | --- |
| **Route** | 2–128 points in order | A line with an estimated total distance. |
| **Boundary** | 3–128 distinct points around the edge | A closed outline with an estimated perimeter. The app closes the shape for you. |
| **Circle** | The center, then one point on the edge | A circle with the estimated radius. |
| **Annotated point** | One point | A marker with your text. |

1. Pan until the crosshair is on the first position. Tap **Add point**.
2. Move the map to each next position and tap **Add point** again. Use **Undo point** to remove the last placement. Repeated positions cannot be saved.
3. Tap **Save drawing** and enter a **Drawing name** or **Annotation** of 1–120 characters. To abandon a draft, use **Cancel drawing** and confirm when prompted.
4. Return to **Drawings**. Tap a saved item to focus it, toggle **Visible** to show or hide it without moving the map, or use **Delete drawing** and confirm. Tap a drawing marker on the map for its label and measurements.

For example, choose **Boundary**, place four distinct corners around a campsite and save **Camp perimeter**. Do not add the first corner a second time. To mark a search radius, choose **Circle** and place the center at camp and the second point on the intended perimeter.

If saving is unavailable, check the required point count, remove duplicates and make sure the route length, perimeter or radius reaches at least one metre. The library holds **100 drawings**. Saved shapes persist, while visibility and unfinished drafts are temporary. Distances are geometric estimates along the Earth’s surface. They do not account for slopes or provide route guidance.
